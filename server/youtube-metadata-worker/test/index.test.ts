import { beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";

class MemoryKv {
  private readonly values = new Map<string, string>();
  async get(key: string) { return this.values.get(key) ?? null; }
  async put(key: string, value: string) { this.values.set(key, value); }
}

const env = {
  YOUTUBE_DATA_API_KEY: "test-key",
  ALLOWED_ORIGINS: "https://app.example.test",
  RATE_LIMIT_KV: new MemoryKv(),
  RESPONSE_CACHE: new MemoryKv(),
};

describe("YouTube metadata worker", () => {
  beforeEach(() => vi.restoreAllMocks());

  it("returns search metadata and preserves the next page token", async () => {
    const fetchMock = vi.fn()
      .mockResolvedValueOnce(new Response(JSON.stringify({
        items: [{
          id: { videoId: "abcdefghijk" },
          snippet: {
            title: "Test track",
            channelTitle: "Test artist",
            publishedAt: "2026-12-01T00:00:00Z",
            thumbnails: { medium: { url: "https://img.example.test/thumb.jpg" } },
          },
        }],
        nextPageToken: "next_page",
      }), { status: 200 }))
      .mockResolvedValueOnce(new Response(JSON.stringify({
        items: [{ id: "abcdefghijk", statistics: { viewCount: "12345" } }],
      }), { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);

    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/search?q=test%20track", {
        headers: { origin: "https://app.example.test", "cf-connecting-ip": "192.0.2.1" },
      }),
      env as never,
    );
    const body = await response.json() as { items: Array<Record<string, unknown>>; nextPageToken: string };

    expect(response.status).toBe(200);
    expect(body.items[0]).toMatchObject({
      videoId: "abcdefghijk",
      title: "Test track",
      channelTitle: "Test artist",
      watchUrl: "https://www.youtube.com/watch?v=abcdefghijk",
      publishedAt: "2026-12-01T00:00:00Z",
      viewCount: 12345,
    });
    expect(body.nextPageToken).toBe("next_page");
    expect(fetchMock).toHaveBeenCalledTimes(2);
    expect(String(fetchMock.mock.calls[0]?.[0])).toContain("key=test-key");
    expect(String(fetchMock.mock.calls[1]?.[0])).toContain("part=snippet%2Cstatistics%2CcontentDetails");
    expect(String(fetchMock.mock.calls[1]?.[0])).toContain("id=abcdefghijk");
  });

  it("rejects unapproved origins before contacting YouTube", async () => {
    const fetchMock = vi.fn();
    vi.stubGlobal("fetch", fetchMock);
    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/search?q=hello", {
        headers: { origin: "https://evil.example.test" },
      }),
      env as never,
    );
    expect(response.status).toBe(403);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("validates search query and playlist identifiers", async () => {
    const shortQuery = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/search?q=x"),
      env as never,
    );
    const invalidPlaylist = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/playlist-items?playlistId=bad!"),
      env as never,
    );
    expect(shortQuery.status).toBe(400);
    expect(invalidPlaylist.status).toBe(400);
  });

  it("returns playlist video metadata and the next page token", async () => {
    const fetchMock = vi.fn().mockResolvedValue(new Response(JSON.stringify({
      items: [{
        snippet: {
          title: "Playlist song",
          channelTitle: "Playlist artist",
          resourceId: { videoId: "abcdefghijk" },
        },
      }],
      nextPageToken: "playlist-next",
    }), { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);

    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/playlist-items?playlistId=PL1234567890&pageToken=page-1", {
        headers: { origin: "https://app.example.test", "cf-connecting-ip": "192.0.2.2" },
      }),
      env as never,
    );
    const body = await response.json() as { items: Array<Record<string, unknown>>; nextPageToken: string };

    expect(response.status).toBe(200);
    expect(body.items[0]).toMatchObject({
      videoId: "abcdefghijk",
      title: "Playlist song",
      channelTitle: "Playlist artist",
    });
    expect(body.nextPageToken).toBe("playlist-next");
    expect(String(fetchMock.mock.calls[0]?.[0])).toContain("playlistId=PL1234567890");
  });

  it("maps YouTube quota exhaustion to HTTP 429", async () => {
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue(new Response(JSON.stringify({
      error: { errors: [{ reason: "quotaExceeded" }], message: "quota" },
    }), { status: 403 })));
    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/search?q=hello"),
      env as never,
    );
    expect(response.status).toBe(429);
    expect(await response.json()).toMatchObject({ error: "quotaExceeded", retryable: true });
  });

  it("serves a cached response without spending another upstream request", async () => {
    const fetchMock = vi.fn().mockResolvedValue(new Response(JSON.stringify({ items: [] }), { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);
    const request = new Request("https://worker.example.test/v1/youtube/search?q=cached");
    await worker.fetch(request, env as never);
    await worker.fetch(request, env as never);
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("accepts opaque Google page tokens containing URL-safe punctuation", async () => {
    const fetchMock = vi.fn().mockResolvedValue(new Response(JSON.stringify({ items: [] }), { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);
    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/search?q=hello&pageToken=abc%2Bdef%2Fghi%3D", {
        headers: { origin: "https://app.example.test", "cf-connecting-ip": "192.0.2.3" },
      }),
      env as never,
    );
    expect(response.status).toBe(200);
    expect(String(fetchMock.mock.calls[0]?.[0])).toContain("pageToken=abc%2Bdef%2Fghi%3D");
  });

  it("fails closed when the rate-limit store is unavailable", async () => {
    const brokenEnv = {
      ...env,
      RATE_LIMIT_KV: {
        get: async () => { throw new Error("KV unavailable"); },
        put: async () => {},
      },
    };
    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/search?q=hello", {
        headers: { origin: "https://app.example.test", "cf-connecting-ip": "192.0.2.4" },
      }),
      brokenEnv as never,
    );
    expect(response.status).toBe(503);
    expect(await response.json()).toMatchObject({ error: "rate_limit_unavailable", retryable: true });
  });

  it("loads the latest feed using the YouTube date ordering", async () => {
    const fetchMock = vi.fn().mockResolvedValue(new Response(JSON.stringify({ items: [] }), { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);
    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/feed?category=latest", {
        headers: { origin: "https://app.example.test", "cf-connecting-ip": "192.0.2.6" },
      }),
      env as never,
    );
    expect(response.status).toBe(200);
    expect(String(fetchMock.mock.calls[0]?.[0])).toContain("order=date");
    expect(String(fetchMock.mock.calls[0]?.[0])).toContain("type=video");
  });

  it("loads live videos using the YouTube live event filter", async () => {
    const fetchMock = vi.fn().mockResolvedValue(new Response(JSON.stringify({ items: [] }), { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);
    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/feed?category=live", {
        headers: { origin: "https://app.example.test", "cf-connecting-ip": "192.0.2.7" },
      }),
      env as never,
    );
    expect(response.status).toBe(200);
    expect(String(fetchMock.mock.calls[0]?.[0])).toContain("eventType=live");
    expect(String(fetchMock.mock.calls[0]?.[0])).toContain("order=date");
  });

  it("rejects unknown feed categories", async () => {
    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/feed?category=unknown", {
        headers: { origin: "https://app.example.test", "cf-connecting-ip": "192.0.2.8" },
      }),
      env as never,
    );
    expect(response.status).toBe(400);
    expect(await response.json()).toMatchObject({ error: "invalid_feed_category" });
  });

  it("returns the popular feed with channel avatar and duration metadata", async () => {
    const fetchMock = vi.fn()
      .mockResolvedValueOnce(new Response(JSON.stringify({
        items: [{
          id: "abcdefghijk",
          snippet: {
            title: "Popular track",
            channelTitle: "Popular artist",
            channelId: "UCabcdefghij",
            tags: ["thai music", "live"],
            thumbnails: { medium: { url: "https://img.example.test/feed.jpg" } },
          },
          contentDetails: { duration: "PT3M5S" },
          statistics: { viewCount: "98765", likeCount: "4321" },
        }],
        nextPageToken: "feed-next",
      }), { status: 200 }))
      .mockResolvedValueOnce(new Response(JSON.stringify({
        items: [{
          id: "UCabcdefghij",
          snippet: { thumbnails: { default: { url: "https://img.example.test/channel.jpg" } } },
          statistics: { subscriberCount: "123456", hiddenSubscriberCount: false },
        }],
      }), { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);

    const response = await worker.fetch(
      new Request("https://worker.example.test/v1/youtube/feed?region=TH&pageToken=feed-page", {
        headers: { origin: "https://app.example.test", "cf-connecting-ip": "192.0.2.5" },
      }),
      env as never,
    );
    const body = await response.json() as {
      items: Array<Record<string, unknown>>;
      nextPageToken: string;
    };

    expect(response.status).toBe(200);
    expect(body.items[0]).toMatchObject({
      videoId: "abcdefghijk",
      title: "Popular track",
      channelId: "UCabcdefghij",
      channelThumbnailUrl: "https://img.example.test/channel.jpg",
      viewCount: 98765,
      durationSeconds: 185,
      tags: ["thai music", "live"],
      likeCount: 4321,
      subscriberCount: 123456,
    });
    expect(body.nextPageToken).toBe("feed-next");
    expect(String(fetchMock.mock.calls[0]?.[0])).toContain("chart=mostPopular");
    expect(String(fetchMock.mock.calls[0]?.[0])).toContain("regionCode=TH");
  });

});
