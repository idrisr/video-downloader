export {};

type Settings = {
  mode: "clipboard" | "native";
  host: string;
  secret: string;
};

const DEFAULT_HOST = "com.local.urlqueue";
const DEFAULT_MODE: Settings["mode"] = "clipboard";

const hostInput = document.getElementById("host") as HTMLInputElement | null;
const secretInput = document.getElementById("secret") as HTMLInputElement | null;
const saveButton = document.getElementById("save") as HTMLButtonElement | null;
const statusEl = document.getElementById("status") as HTMLDivElement | null;
const modeInputs = Array.from(
  document.querySelectorAll<HTMLInputElement>('input[name="mode"]')
);

function setStatus(message: string): void {
  if (!statusEl) return;
  statusEl.textContent = message;
  if (message.length > 0) {
    setTimeout(() => {
      if (statusEl.textContent === message) {
        statusEl.textContent = "";
      }
    }, 2000);
  }
}

function loadSettings(): Promise<Settings> {
  return new Promise((resolve) => {
    chrome.storage.local.get(["mode", "host", "secret"], (result) => {
      const modeValue = result.mode === "native" ? "native" : DEFAULT_MODE;
      resolve({
        mode: modeValue,
        host: typeof result.host === "string" && result.host.length > 0 ? result.host : DEFAULT_HOST,
        secret: typeof result.secret === "string" ? result.secret : "",
      });
    });
  });
}

function saveSettings(settings: Settings): Promise<void> {
  return new Promise((resolve) => {
    chrome.storage.local.set(settings, () => resolve());
  });
}

async function init(): Promise<void> {
  const settings = await loadSettings();
  for (const input of modeInputs) {
    input.checked = input.value === settings.mode;
  }
  if (hostInput) hostInput.value = settings.host;
  if (secretInput) secretInput.value = settings.secret;
}

saveButton?.addEventListener("click", async () => {
  const selectedMode =
    modeInputs.find((input) => input.checked)?.value === "native" ? "native" : DEFAULT_MODE;
  const host = hostInput?.value.trim() || DEFAULT_HOST;
  const secret = secretInput?.value.trim() || "";
  await saveSettings({ mode: selectedMode, host, secret });
  setStatus("Saved.");
});

void init();
