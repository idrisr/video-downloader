export {};

const DEFAULT_ENDPOINT = "http://127.0.0.1:17845/ingest";
const BADGE_CLEAR_DELAY_MS = 1500;
const MAX_BADGE_COUNT = 99;

type Settings = {
  mode: "clipboard" | "http";
  endpoint: string;
};

type CapturePayload = {
  urls: string[];
};

const DEFAULT_MODE: Settings["mode"] = "http";

function getSettings(): Promise<Settings> {
  return new Promise((resolve) => {
    chrome.storage.local.get(["mode", "endpoint"], (result) => {
      resolve({
        mode: result.mode === "clipboard" ? "clipboard" : DEFAULT_MODE,
        endpoint:
          typeof result.endpoint === "string" && result.endpoint.length > 0
            ? result.endpoint
            : DEFAULT_ENDPOINT,
      });
    });
  });
}

const actionApi =
  ((chrome as any).action as typeof chrome.action | undefined) ??
  ((chrome as any).browserAction as typeof chrome.browserAction | undefined);

function setBadge(text: string, color: string): void {
  if (!actionApi) return;
  actionApi.setBadgeBackgroundColor({ color });
  actionApi.setBadgeText({ text });
  if (text.length > 0) {
    setTimeout(() => actionApi.setBadgeText({ text: "" }), BADGE_CLEAR_DELAY_MS);
  }
}

function setBadgeSuccess(count: number): void {
  const text =
    count <= 0 ? "0" : count > MAX_BADGE_COUNT ? `${MAX_BADGE_COUNT}+` : String(count);
  setBadge(text, "#2e7d32");
}

function getAllTabs(): Promise<chrome.tabs.Tab[]> {
  return new Promise((resolve) => {
    chrome.tabs.query({}, (tabs) => resolve(tabs));
  });
}

async function sendToHttp(endpoint: string, payload: CapturePayload): Promise<void> {
  const response = await fetch(endpoint, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json",
    },
    body: JSON.stringify(payload),
  });

  const raw = await response.text();
  let data: { error?: string; message?: string } = {};
  if (raw) {
    try {
      data = JSON.parse(raw) as { error?: string; message?: string };
    } catch {
      data = {};
    }
  }

  if (!response.ok) {
    throw new Error(data.error || data.message || `HTTP ${response.status}`);
  }

  if (data.error) {
    throw new Error(data.error);
  }
}

function copyToClipboard(url: string): Promise<void> {
  return new Promise((resolve, reject) => {
    try {
      const textarea = document.createElement("textarea");
      textarea.value = url;
      textarea.style.position = "fixed";
      textarea.style.opacity = "0";
      document.body.appendChild(textarea);
      textarea.focus();
      textarea.select();
      const ok = document.execCommand("copy");
      document.body.removeChild(textarea);
      if (!ok) {
        reject(new Error("Clipboard write failed."));
        return;
      }
      resolve();
    } catch (err) {
      reject(new Error("Clipboard write failed."));
    }
  });
}

function isAllowedHost(hostname: string): boolean {
  const host = hostname.toLowerCase();
  return host === "youtube.com" || host === "youtu.be" || host.endsWith(".youtube.com");
}

function isYoutubeVideoUrl(parsed: URL): boolean {
  const host = parsed.hostname.toLowerCase();
  if (host === "youtu.be") {
    return parsed.pathname.length > 1;
  }
  if (host === "youtube.com" || host.endsWith(".youtube.com")) {
    if (parsed.pathname === "/watch") {
      const v = parsed.searchParams.get("v");
      return typeof v === "string" && v.trim().length > 0;
    }
    if (parsed.pathname.startsWith("/shorts/")) {
      return parsed.pathname.length > "/shorts/".length;
    }
    return false;
  }
  return false;
}

function extractYoutubeUrl(rawUrl: string): string | null {
  const trimmed = rawUrl.trim();
  if (trimmed.length === 0) return null;
  let parsed: URL;
  try {
    parsed = new URL(trimmed);
  } catch {
    return null;
  }
  if (!isAllowedHost(parsed.hostname)) return null;
  if (parsed.protocol !== "http:" && parsed.protocol !== "https:") return null;
  if (!isYoutubeVideoUrl(parsed)) return null;
  return parsed.toString();
}

function collectYoutubeUrls(tabs: chrome.tabs.Tab[]): string[] {
  const urls: string[] = [];
  for (const tab of tabs) {
    if (!tab.url) continue;
    const youtubeUrl = extractYoutubeUrl(tab.url);
    if (youtubeUrl) {
      urls.push(youtubeUrl);
    }
  }
  return urls;
}

async function captureCurrentTab(): Promise<void> {
  try {
    const tabs = await getAllTabs();
    if (tabs.length === 0) {
      throw new Error("No open tabs found.");
    }
    const settings = await getSettings();
    const urls = collectYoutubeUrls(tabs);
    if (urls.length === 0) {
      throw new Error("No YouTube video URLs found in open tabs.");
    }
    if (settings.mode === "clipboard") {
      await copyToClipboard(urls.join("\n"));
      setBadgeSuccess(urls.length);
      return;
    }

    const payload: CapturePayload = {
      urls,
    };
    await sendToHttp(settings.endpoint, payload);
    setBadgeSuccess(urls.length);
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unknown error";
    setBadge("ERR", "#b71c1c");
    console.error("Failed to send URL:", message);
  }
}

if (actionApi?.onClicked) {
  actionApi.onClicked.addListener(() => {
    void captureCurrentTab();
  });
}

chrome.commands.onCommand.addListener((command) => {
  if (command === "capture-url") {
    void captureCurrentTab();
  }
});
