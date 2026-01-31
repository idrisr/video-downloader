export {};

type Settings = {
  mode: "clipboard" | "native";
  host: string;
  secret: string;
};

const DEFAULT_HOST = "com.local.urlqueue";
const DEFAULT_MODE: Settings["mode"] = "native";

const hostInput = document.getElementById("host") as HTMLInputElement | null;
const secretInput = document.getElementById("secret") as HTMLInputElement | null;
const saveButton = document.getElementById("save") as HTMLButtonElement | null;
const statusEl = document.getElementById("status") as HTMLDivElement | null;
const modeHintEl = document.getElementById("mode-hint") as HTMLDivElement | null;
const nativeSettingsEl = document.getElementById("native-settings") as HTMLDivElement | null;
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
  updateModeUi(settings.mode);
  if (hostInput) hostInput.value = settings.host;
  if (secretInput) secretInput.value = settings.secret;
}

function updateModeUi(mode: Settings["mode"]): void {
  const isNative = mode === "native";
  if (nativeSettingsEl) {
    nativeSettingsEl.style.opacity = isNative ? "1" : "0.6";
  }
  if (hostInput) hostInput.disabled = !isNative;
  if (secretInput) secretInput.disabled = !isNative;
  if (modeHintEl) {
    modeHintEl.textContent = isNative
      ? "Native host mode sends the URL to your local service."
      : "Clipboard mode copies the URL to your clipboard.";
  }
}

saveButton?.addEventListener("click", async () => {
  const selectedMode =
    modeInputs.find((input) => input.checked)?.value === "native" ? "native" : DEFAULT_MODE;
  const host = hostInput?.value.trim() || DEFAULT_HOST;
  const secret = secretInput?.value.trim() || "";
  await saveSettings({ mode: selectedMode, host, secret });
  updateModeUi(selectedMode);
  setStatus("Saved.");
});

for (const input of modeInputs) {
  input.addEventListener("change", () => {
    const mode = input.value === "native" ? "native" : DEFAULT_MODE;
    updateModeUi(mode);
  });
}

void init();
