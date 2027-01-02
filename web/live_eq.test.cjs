const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, 'live_eq.js'), 'utf8');

function createHarness({ audio = true, contextError = false, pendingShare } = {}) {
  const tracks = [
    { stopped: false, listeners: {}, stop() { this.stopped = true; }, addEventListener(name, fn) { this.listeners[name] = fn; } },
    { stopped: false, listeners: {}, stop() { this.stopped = true; }, addEventListener(name, fn) { this.listeners[name] = fn; } },
  ];
  const stream = {
    getAudioTracks: () => audio ? [tracks[0]] : [],
    getTracks: () => tracks,
  };
  const calls = [];
  class AudioNode {
    connect(next) { return next; }
  }
  class Filter extends AudioNode {
    constructor() {
      super();
      this.frequency = { value: 0 };
      this.Q = { value: 0 };
      this.gain = { value: 0 };
    }
  }
  class AudioContextMock {
    constructor() {
      if (contextError) throw new Error('AudioContext unavailable');
      this.state = 'running';
      this.destination = new AudioNode();
      this.closed = false;
    }
    createMediaStreamSource() { return new AudioNode(); }
    createBiquadFilter() { return new Filter(); }
    createDynamicsCompressor() {
      return Object.assign(new AudioNode(), { threshold: { value: 0 } });
    }
    async close() { this.closed = true; this.state = 'closed'; }
  }
  let resolveShare;
  const mediaDevices = {
    getDisplayMedia: async (options) => {
      calls.push(options);
      if (pendingShare) {
        return new Promise((resolve) => { resolveShare = () => resolve(stream); });
      }
      return stream;
    },
  };
  const window = {};
  const context = {
    window,
    navigator: { mediaDevices },
    AudioContext: AudioContextMock,
    MediaStream: class { constructor(inputTracks) { this.tracks = inputTracks; } },
  };
  vm.runInNewContext(source, context, { filename: 'live_eq.js' });
  return { window, tracks, stream, calls, getResolveShare: () => resolveShare };
}

test('captures shared tab audio with local source playback suppressed and releases it on stop', async () => {
  const harness = createHarness();
  assert.equal(await harness.window.liveEqStart(Array(10).fill(0)), 'live');
  assert.equal(harness.calls[0].suppressLocalAudioPlayback, true);
  assert.equal(harness.window.__liveEq.filters.length, 10);
  await harness.window.liveEqStop();
  assert.equal(harness.window.__liveEq, null);
  assert.equal(harness.tracks.every((track) => track.stopped), true);
});

test('releases the display stream when the user does not share audio', async () => {
  const harness = createHarness({ audio: false });
  await assert.rejects(
    harness.window.liveEqStart(Array(10).fill(0)),
    /No audio shared/,
  );
  assert.equal(harness.tracks.every((track) => track.stopped), true);
  assert.equal(harness.window.__liveEq, null);
});

test('releases the display stream when AudioContext setup fails', async () => {
  const harness = createHarness({ contextError: true });
  await assert.rejects(
    harness.window.liveEqStart(Array(10).fill(0)),
    /AudioContext unavailable/,
  );
  assert.equal(harness.tracks.every((track) => track.stopped), true);
  assert.equal(harness.window.__liveEq, null);
});

test('stop cancels a pending browser share prompt and cleans up its late result', async () => {
  const harness = createHarness({ pendingShare: true });
  const starting = harness.window.liveEqStart(Array(10).fill(0));
  await Promise.resolve();
  await harness.window.liveEqStop();
  harness.getResolveShare()();
  await assert.rejects(starting, /cancelled/);
  assert.equal(harness.tracks.every((track) => track.stopped), true);
  assert.equal(harness.window.__liveEq, null);
});

test('a new capture replaces and releases the previous capture', async () => {
  const harness = createHarness();
  await harness.window.liveEqStart(Array(10).fill(0));
  const previous = harness.window.__liveEq;
  await harness.window.liveEqStart(Array(10).fill(1));
  assert.equal(previous.ctx.state, 'closed');
  assert.equal(previous.stream.getTracks().every((track) => track.stopped), true);
  assert.equal(harness.window.__liveEq.filters[0].gain.value, 1);
  await harness.window.liveEqStop();
});
