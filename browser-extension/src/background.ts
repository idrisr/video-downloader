export {};

const DEFAULT_HOST = "com.local.urlqueue";
const BADGE_CLEAR_DELAY_MS = 1500;

type Settings = {
  mode: "clipboard" | "native";
  host: string;
  secret: string;
};

type CapturePayload = {
  url: string;
  title: string;
  source: string;
  captured_at: string;
  secret?: string;
};

const DEFAULT_MODE: Settings["mode"] = "clipboard";

function getSettings(): Promise<Settings> {
  return new Promise((resolve) => {
    chrome.storage.local.get(["mode", "host", "secret"], (result) => {
      resolve({
        mode: result.mode === "native" ? "native" : DEFAULT_MODE,
        host: typeof result.host === "string" && result.host.length > 0 ? result.host : DEFAULT_HOST,
        secret: typeof result.secret === "string" ? result.secret : "",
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

function sendToNative(host: string, payload: CapturePayload): Promise<void> {
  return new Promise((resolve, reject) => {
    chrome.runtime.sendNativeMessage(host, payload, () => {
      const err = chrome.runtime.lastError;
      if (err) {
        reject(new Error(err.message));
        return;
      }
      resolve();
    });
  });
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

async function captureCurrentTab(): Promise<void> {
  try {
    const tab = await getActiveTab();
    if (!tab.url) {
      throw new Error("Active tab has no URL.");
    }
    if (typeof tab.id !== "number") {
      throw new Error("Active tab has no id.");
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
    if (settings.secret.trim().length > 0) {
      payload.secret = settings.secret.trim();
    }

    await sendToNative(settings.host, payload);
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
