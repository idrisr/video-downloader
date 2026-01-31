export {};

type Settings = {
  mode: "clipboard" | "http";
  endpoint: string;
  token: string;
};

const DEFAULT_ENDPOINT = "http://127.0.0.1:17845/ingest";
const DEFAULT_MODE: Settings["mode"] = "http";

const endpointInput = document.getElementById("endpoint") as HTMLInputElement | null;
const tokenInput = document.getElementById("token") as HTMLInputElement | null;
const saveButton = document.getElementById("save") as HTMLButtonElement | null;
const statusEl = document.getElementById("status") as HTMLDivElement | null;
const modeHintEl = document.getElementById("mode-hint") as HTMLDivElement | null;
const httpSettingsEl = document.getElementById("http-settings") as HTMLDivElement | null;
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
    chrome.storage.local.get(["mode", "endpoint", "token"], (result) => {
      const modeValue = result.mode === "clipboard" ? "clipboard" : DEFAULT_MODE;
      resolve({
        mode: modeValue,
        endpoint:
          typeof result.endpoint === "string" && result.endpoint.length > 0
            ? result.endpoint
            : DEFAULT_ENDPOINT,
        token: typeof result.token === "string" ? result.token : "",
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
  if (endpointInput) endpointInput.value = settings.endpoint;
  if (tokenInput) tokenInput.value = settings.token;
}

function updateModeUi(mode: Settings["mode"]): void {
  const isHttp = mode === "http";
  if (httpSettingsEl) {
    httpSettingsEl.style.opacity = isHttp ? "1" : "0.6";
  }
  if (endpointInput) endpointInput.disabled = !isHttp;
  if (tokenInput) tokenInput.disabled = !isHttp;
  if (modeHintEl) {
    modeHintEl.textContent = isHttp
      ? "Local API mode sends the URL to your local HTTP service."
      : "Clipboard mode copies the URL to your clipboard.";
  }
}

saveButton?.addEventListener("click", async () => {
  const selectedMode =
    modeInputs.find((input) => input.checked)?.value === "clipboard" ? "clipboard" : DEFAULT_MODE;
  const endpoint = endpointInput?.value.trim() || DEFAULT_ENDPOINT;
  const token = tokenInput?.value.trim() || "";
  await saveSettings({ mode: selectedMode, endpoint, token });
  updateModeUi(selectedMode);
  setStatus("Saved.");
});

for (const input of modeInputs) {
  input.addEventListener("change", () => {
    const mode = input.value === "clipboard" ? "clipboard" : DEFAULT_MODE;
    updateModeUi(mode);
  });
}

void init();
