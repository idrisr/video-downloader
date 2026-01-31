export {};

const DEFAULT_ENDPOINT = "http://127.0.0.1:17845/ingest";
const BADGE_CLEAR_DELAY_MS = 1500;

type Settings = {
  mode: "clipboard" | "http";
  endpoint: string;
  token: string;
};

type CapturePayload = {
  url: string;
  title: string;
  source: string;
  captured_at: string;
};

const DEFAULT_MODE: Settings["mode"] = "http";

function getSettings(): Promise<Settings> {
  return new Promise((resolve) => {
    chrome.storage.local.get(["mode", "endpoint", "token"], (result) => {
      resolve({
        mode: result.mode === "clipboard" ? "clipboard" : DEFAULT_MODE,
        endpoint:
          typeof result.endpoint === "string" && result.endpoint.length > 0
            ? result.endpoint
            : DEFAULT_ENDPOINT,
        token: typeof result.token === "string" ? result.token : "",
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

function getActiveTab(): Promise<chrome.tabs.Tab> {
  return new Promise((resolve, reject) => {
    chrome.tabs.query({ active: true, currentWindow: true }, (tabs) => {
      const tab = tabs[0];
      if (!tab) {
        reject(new Error("No active tab found."));
        return;
      }
      resolve(tab);
    });
  });
}

async function sendToHttp(endpoint: string, payload: CapturePayload, token: string): Promise<void> {
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    Accept: "application/json",
  };
  const trimmed = token.trim();
  if (trimmed.length > 0) {
    headers.Authorization = `Bearer ${trimmed}`;
  }

  const response = await fetch(endpoint, {
    method: "POST",
    headers,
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

function isHttpUrl(url: string): boolean {
  return /^https?:\/\//i.test(url);
}

async function captureCurrentTab(): Promise<void> {
  try {
    const tab = await getActiveTab();
    if (!tab.url) {
      throw new Error("Active tab has no URL.");
    }
    if (typeof tab.id !== "number") {
      throw new Error("Active tab has no id.");
    }
    if (!isHttpUrl(tab.url)) {
      throw new Error("Only http/https pages can be captured.");
    }
    const settings = await getSettings();
    if (settings.mode === "clipboard") {
      await copyToClipboard(tab.url);
      setBadge("OK", "#2e7d32");
      return;
    }

    const payload: CapturePayload = {
      url: tab.url,
      title: tab.title ?? "",
      source: "browser-extension",
      captured_at: new Date().toISOString(),
    };
    await sendToHttp(settings.endpoint, payload, settings.token);
    setBadge("OK", "#2e7d32");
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
