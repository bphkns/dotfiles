// Keep this filename versioned. Chromium caches service workers for extensions
// loaded via --load-extension, so a new URL forces registration of new code.

const HOST = 'com.bikash.profile_windows';
const DEBOUNCE_MS = 40;

// The open port keeps this worker alive, and its closing tells the host the
// profile is gone.
let port = null;
let timer = null;

function hostPort() {
  if (port) return port;

  port = chrome.runtime.connectNative(HOST);
  port.onDisconnect.addListener(() => {
    void chrome.runtime.lastError;
    port = null;
  });
  return port;
}

function activeTitle(win) {
  const tab = (win.tabs || []).find((candidate) => candidate.active);
  return tab && tab.title ? tab.title : '';
}

async function report() {
  const [info, windows] = await Promise.all([
    chrome.identity.getProfileUserInfo({ accountStatus: 'ANY' }),
    chrome.windows.getAll({ populate: true }),
  ]);

  hostPort().postMessage({
    email: info.email,
    windows: windows.map((win) => ({ title: activeTitle(win), focused: win.focused })),
  });
}

function schedule() {
  clearTimeout(timer);
  timer = setTimeout(() => {
    report().catch(() => {});
  }, DEBOUNCE_MS);
}

chrome.windows.onCreated.addListener(schedule);
chrome.windows.onRemoved.addListener(schedule);
chrome.windows.onFocusChanged.addListener(schedule);
chrome.tabs.onActivated.addListener(schedule);
chrome.tabs.onUpdated.addListener((tabId, change, tab) => {
  if (tab.active && change.title !== undefined) schedule();
});
chrome.runtime.onStartup.addListener(schedule);
chrome.runtime.onInstalled.addListener(schedule);

schedule();
