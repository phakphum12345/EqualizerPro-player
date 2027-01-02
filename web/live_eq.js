window.__liveEq = null;

let captureGeneration = 0;

window.liveEqStart = async function (gains) {
  // Replace an existing session before requesting another browser share.
  await window.liveEqStop();
  const generation = ++captureGeneration;
  let stream;
  let ctx;

  try {
    stream = await navigator.mediaDevices.getDisplayMedia({
      video: true,
      audio: {
        echoCancellation: false,
        noiseSuppression: false,
        autoGainControl: false,
      },
      preferCurrentTab: false,
      selfBrowserSurface: 'exclude',
      systemAudio: 'include',
      // Mute the captured source locally so only the EQ output is audible.
      suppressLocalAudioPlayback: true,
    });

    if (generation !== captureGeneration) {
      throw new Error('Tab audio capture was cancelled.');
    }

    const audioTracks = stream.getAudioTracks();
    if (!audioTracks.length) {
      throw new Error('No audio shared. Pick a tab and tick Share tab audio.');
    }

    ctx = new AudioContext({ sampleRate: 48000 });
    const source = ctx.createMediaStreamSource(new MediaStream(audioTracks));
    const freqs = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
    let node = source;
    const filters = freqs.map((frequency, index) => {
      const filter = ctx.createBiquadFilter();
      filter.type = index === 0
        ? 'lowshelf'
        : (index === freqs.length - 1 ? 'highshelf' : 'peaking');
      filter.frequency.value = frequency;
      filter.Q.value = 1.0;
      filter.gain.value = Number.isFinite(gains[index]) ? gains[index] : 0;
      node.connect(filter);
      node = filter;
      return filter;
    });
    const compressor = ctx.createDynamicsCompressor();
    compressor.threshold.value = -0.6;
    node.connect(compressor);
    compressor.connect(ctx.destination);

    if (generation !== captureGeneration) {
      throw new Error('Tab audio capture was cancelled.');
    }

    const capture = { ctx, stream, filters };
    window.__liveEq = capture;
    audioTracks.forEach((track) => {
      track.addEventListener('ended', () => {
        if (window.__liveEq === capture) {
          void window.liveEqStop();
        }
      }, { once: true });
    });
    return 'live';
  } catch (error) {
    // getDisplayMedia may succeed before AudioContext or graph setup fails.
    // Always release the share and context on every unsuccessful start path.
    if (stream) stream.getTracks().forEach((track) => track.stop());
    if (ctx && ctx.state !== 'closed') {
      try {
        await ctx.close();
      } catch (_) {
        // Cleanup is best-effort after a failed browser audio setup.
      }
    }
    throw error;
  }
};

window.liveEqSetGains = function (gains) {
  const capture = window.__liveEq;
  if (!capture) return;
  capture.filters.forEach((filter, index) => {
    filter.gain.value = Number.isFinite(gains[index]) ? gains[index] : 0;
  });
};

window.liveEqStop = async function () {
  // Invalidate a pending permission prompt or graph construction.
  captureGeneration += 1;
  const capture = window.__liveEq;
  window.__liveEq = null;
  if (!capture) return;

  capture.stream.getTracks().forEach((track) => track.stop());
  if (capture.ctx.state !== 'closed') {
    try {
      await capture.ctx.close();
    } catch (_) {
      // A browser may already have closed the context during page teardown.
    }
  }
};
