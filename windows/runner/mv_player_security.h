#pragma once

#include <cwctype>
#include <string>
#include <string_view>

namespace aonia {

inline bool EndsWithInsensitive(std::wstring_view value,
                                std::wstring_view suffix) {
  if (value.size() < suffix.size()) return false;
  const size_t offset = value.size() - suffix.size();
  for (size_t i = 0; i < suffix.size(); ++i) {
    if (std::towlower(value[offset + i]) != std::towlower(suffix[i])) {
      return false;
    }
  }
  return true;
}

inline bool EqualsInsensitive(std::wstring_view a, std::wstring_view b) {
  if (a.size() != b.size()) return false;
  for (size_t i = 0; i < a.size(); ++i) {
    if (std::towlower(a[i]) != std::towlower(b[i])) return false;
  }
  return true;
}

// Validates that an MV video/cover URL points strictly to official NetEase
// media domains on HTTP/HTTPS with no embedded userinfo or non-standard ports.
inline bool IsAllowedMvMediaUrl(std::wstring_view url) {
  size_t host_start = 0;
  if (url.rfind(L"https://", 0) == 0) {
    host_start = 8;
  } else if (url.rfind(L"http://", 0) == 0) {
    host_start = 7;
  } else {
    return false;
  }

  size_t authority_end = url.find_first_of(L"/?#", host_start);
  if (authority_end == std::wstring_view::npos) authority_end = url.size();
  const std::wstring_view authority =
      url.substr(host_start, authority_end - host_start);
  if (authority.empty() || authority.find(L'@') != std::wstring_view::npos) {
    return false;
  }

  std::wstring_view host = authority;
  const size_t colon = authority.find(L':');
  if (colon != std::wstring_view::npos) {
    host = authority.substr(0, colon);
    const std::wstring_view port = authority.substr(colon + 1);
    if (port != L"80" && port != L"443") return false;
  }
  if (host.empty()) return false;

  constexpr std::wstring_view kAllowed[] = {
      L"126.net", L"127.net", L"163.com", L"163yun.com", L"netease.com",
  };
  for (const auto domain : kAllowed) {
    if (EqualsInsensitive(host, domain)) return true;
    std::wstring dot_domain = L".";
    dot_domain.append(domain);
    if (EndsWithInsensitive(host, dot_domain)) return true;
  }
  return false;
}

inline std::string SanitizeAccentHex(std::string_view hex) {
  if (hex.size() == 7 && hex[0] == '#') {
    bool valid = true;
    for (size_t i = 1; i < 7; ++i) {
      const char c = hex[i];
      const bool ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') ||
                      (c >= 'A' && c <= 'F');
      if (!ok) {
        valid = false;
        break;
      }
    }
    if (valid) return std::string(hex);
  }
  return "#e11d48";
}

inline std::string EscapeJsonString(std::string_view input) {
  std::string out;
  out.reserve(input.size() + 8);
  out.push_back('"');
  constexpr char kHex[] = "0123456789abcdef";
  for (unsigned char c : input) {
    switch (c) {
      case '"':
        out += "\\\"";
        break;
      case '\\':
        out += "\\\\";
        break;
      case '\b':
        out += "\\b";
        break;
      case '\f':
        out += "\\f";
        break;
      case '\n':
        out += "\\n";
        break;
      case '\r':
        out += "\\r";
        break;
      case '\t':
        out += "\\t";
        break;
      case '<':
        out += "\\u003c";
        break;
      case '>':
        out += "\\u003e";
        break;
      case '&':
        out += "\\u0026";
        break;
      case '/':
        out += "\\/";
        break;
      default:
        if (c < 0x20) {
          out += "\\u00";
          out.push_back(kHex[(c >> 4) & 0xf]);
          out.push_back(kHex[c & 0xf]);
        } else {
          out.push_back(static_cast<char>(c));
        }
        break;
    }
  }
  out.push_back('"');
  return out;
}

inline std::string BuildMvPlayerHtml(std::string_view accent_hex,
                                     bool dark = true) {
  const std::string accent = SanitizeAccentHex(accent_hex);
  std::string html = R"HTML(<!doctype html>
<html lang="zh-CN" data-theme=")HTML";
  html += dark ? "dark" : "light";
  html += R"HTML(">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Aonia MV</title>
<style>
:root{
  --accent:)HTML";
  html += accent;
  html += R"HTML(;
  --stage-bg:#0c0d11;
  --glass-bg:rgba(14,16,22,.24);
  --glass-strong:rgba(16,18,25,.42);
  --glass-border:rgba(255,255,255,.15);
  --glass-specular:rgba(255,255,255,.18);
  --glass-shadow:0 8px 26px rgba(0,0,0,.22);
  --ink:#f8f9fc;
  --muted:rgba(248,249,252,.72);
  --hover:rgba(255,255,255,.14);
  --track:rgba(255,255,255,.24);
  --buf:rgba(255,255,255,.36);
  --accent-wash:color-mix(in srgb,var(--accent) 26%,rgba(255,255,255,.08));
  --accent-ink:color-mix(in srgb,var(--accent) 88%,#fff);
}
html[data-theme="light"]{
  --glass-bg:rgba(22,25,34,.20);
  --glass-strong:rgba(22,25,34,.38);
  --glass-border:rgba(255,255,255,.24);
  --glass-specular:rgba(255,255,255,.28);
  --glass-shadow:0 8px 24px rgba(10,14,24,.18);
  --ink:#ffffff;
  --muted:rgba(255,255,255,.76);
  --hover:rgba(255,255,255,.16);
  --track:rgba(255,255,255,.26);
  --buf:rgba(255,255,255,.38);
  --accent-wash:color-mix(in srgb,var(--accent) 28%,rgba(255,255,255,.12));
  --accent-ink:color-mix(in srgb,var(--accent) 86%,#fff);
}
*{box-sizing:border-box;user-select:none;-webkit-user-select:none;}
html,body{margin:0;width:100%;height:100%;overflow:hidden;background:var(--stage-bg);color:var(--ink);font-family:"Segoe UI Variable","Microsoft YaHei UI",system-ui,-apple-system,sans-serif;-webkit-font-smoothing:antialiased;}
#stage{position:relative;width:100%;height:100%;display:flex;align-items:center;justify-content:center;background:var(--stage-bg);overflow:hidden;}
#stage.idle{cursor:none;}
.resize-top{position:absolute;top:0;left:12px;right:12px;height:5px;z-index:20;cursor:ns-resize;}
.resize-tl{position:absolute;top:0;left:0;width:12px;height:12px;z-index:21;cursor:nwse-resize;}
.resize-tr{position:absolute;top:0;right:0;width:12px;height:12px;z-index:21;cursor:nesw-resize;}
#stage.fullscreen .resize-top,#stage.fullscreen .resize-tl,#stage.fullscreen .resize-tr,
#stage.maximized .resize-top,#stage.maximized .resize-tl,#stage.maximized .resize-tr{display:none;}
#backdrop{position:absolute;inset:-40px;background-size:cover;background-position:center;filter:blur(46px) brightness(.44) saturate(1.35);opacity:0;transform:scale(1.06);transition:opacity .55s ease;pointer-events:none;}
#backdrop.show{opacity:1;}
video{position:relative;z-index:1;width:100%;height:100%;object-fit:contain;background:transparent;opacity:0;transition:opacity .32s cubic-bezier(.22,1,.36,1);}
video.ready{opacity:1;}
.glass{
  background:var(--glass-bg);
  border:1px solid var(--glass-border);
  backdrop-filter:blur(18px) saturate(145%);
  -webkit-backdrop-filter:blur(18px) saturate(145%);
  box-shadow:inset 0 1px 0 var(--glass-specular),var(--glass-shadow);
  text-shadow:0 1px 6px rgba(0,0,0,.42);
}
.glass-pop{
  background:var(--glass-strong);
  border:1px solid var(--glass-border);
  backdrop-filter:blur(22px) saturate(155%);
  -webkit-backdrop-filter:blur(22px) saturate(155%);
  box-shadow:inset 0 1px 0 var(--glass-specular),0 12px 32px rgba(0,0,0,.28);
  text-shadow:0 1px 5px rgba(0,0,0,.38);
}
.chrome{position:absolute;left:0;right:0;z-index:6;transition:opacity .24s cubic-bezier(.22,1,.36,1),transform .26s cubic-bezier(.22,1,.36,1);}
.chrome.hidden{opacity:0;pointer-events:none;}
#topbar{top:0;padding:10px 12px 12px;display:flex;align-items:center;justify-content:space-between;gap:12px;background:none;pointer-events:none;}
#topbar.hidden{transform:translateY(-8px);}
#drag-zone{position:absolute;top:0;left:0;right:0;height:46px;z-index:0;pointer-events:auto;}
.song-pill{position:relative;z-index:1;pointer-events:auto;display:flex;align-items:center;gap:8px;max-width:min(58%,420px);padding:4px 12px 4px 5px;border-radius:999px;cursor:default;}
.pill-cover{width:26px;height:26px;border-radius:50%;object-fit:cover;flex:none;display:none;box-shadow:0 2px 8px rgba(0,0,0,.24);}
.pill-cover.show{display:block;}
.pill-disc{width:26px;height:26px;border-radius:50%;flex:none;display:flex;align-items:center;justify-content:center;background:var(--accent-wash);color:var(--accent-ink);}
.pill-disc.hide{display:none;}
.meta{min-width:0;display:flex;flex-direction:column;gap:0;}
.title{font-size:12.5px;font-weight:700;letter-spacing:.01em;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;line-height:1.25;}
.sub{font-size:11px;color:var(--muted);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;line-height:1.2;}
.win-pill{position:relative;z-index:1;pointer-events:auto;display:flex;align-items:center;gap:2px;padding:3px;border-radius:999px;}
#stage.fullscreen .win-pill{display:none;}
#hud{position:absolute;top:50%;left:50%;transform:translate(-50%,-50%) scale(.94);z-index:9;padding:8px 16px;border-radius:999px;font-size:12.5px;font-weight:600;letter-spacing:.01em;opacity:0;pointer-events:none;transition:opacity .18s ease,transform .2s cubic-bezier(.22,1,.36,1);}
#hud.show{opacity:1;transform:translate(-50%,-50%) scale(1);}
#dock-wrap{bottom:0;padding:8px 16px 12px;display:flex;justify-content:center;background:none;pointer-events:none;}
#dock-wrap.hidden{transform:translateY(10px);}
.dock{pointer-events:auto;width:100%;max-width:600px;border-radius:22px;padding:5px 12px 6px;display:flex;flex-direction:column;gap:2px;}
.seek-wrap{position:relative;height:24px;display:flex;align-items:center;cursor:pointer;margin:0 2px;}
.seek-track{position:relative;width:100%;height:4px;border-radius:999px;background:var(--track);transition:height .16s cubic-bezier(.22,1,.36,1);}
.seek-wrap:hover .seek-track,.seek-wrap.dragging .seek-track{height:6px;}
.seek-buf{position:absolute;left:0;top:0;bottom:0;width:0;border-radius:999px;background:var(--buf);}
.seek-fill{position:absolute;left:0;top:0;bottom:0;width:0;border-radius:999px;background:var(--accent);box-shadow:0 0 12px color-mix(in srgb,var(--accent) 52%,transparent);}
.seek-thumb{position:absolute;top:50%;left:0;width:13px;height:13px;border-radius:50%;background:#fff;box-shadow:0 1px 8px rgba(0,0,0,.38),0 0 0 1.5px color-mix(in srgb,var(--accent) 45%,transparent);transform:translate(-50%,-50%) scale(.72);opacity:.85;transition:transform .16s cubic-bezier(.34,1.56,.64,1),opacity .16s ease;}
.seek-wrap:hover .seek-thumb,.seek-wrap.dragging .seek-thumb{transform:translate(-50%,-50%) scale(1);opacity:1;}
.seek-tip{position:absolute;bottom:24px;left:0;transform:translateX(-50%) translateY(4px);padding:3px 8px;border-radius:999px;font-size:11px;font-weight:600;font-variant-numeric:tabular-nums;opacity:0;pointer-events:none;transition:opacity .14s ease,transform .14s ease;white-space:nowrap;}
.seek-tip.show{opacity:1;transform:translateX(-50%) translateY(0);}
.ctrl-row{display:flex;align-items:center;justify-content:space-between;gap:8px;}
.group{display:flex;align-items:center;gap:4px;}
button{appearance:none;border:0;background:transparent;color:var(--ink);cursor:pointer;display:inline-flex;align-items:center;justify-content:center;font:inherit;transition:background .16s ease,transform .16s cubic-bezier(.34,1.56,.64,1),color .16s ease,border-color .16s ease;}
button:hover{background:var(--hover);}
button:active{transform:scale(.91);}
.round-btn{width:30px;height:30px;border-radius:50%;}
.win-btn{width:28px;height:28px;border-radius:50%;color:var(--ink);}
.win-btn.close:hover{background:rgba(239,68,68,.24);color:#f87171;}
.play-btn{width:32px;height:32px;border-radius:50%;background:var(--accent-wash);color:var(--accent-ink);}
.play-btn:hover{background:color-mix(in srgb,var(--accent) 28%,var(--glass-bg));}
.chip-btn{height:30px;padding:0 11px;border-radius:999px;font-size:12px;font-weight:600;letter-spacing:.01em;color:var(--ink);background:transparent;}
.chip-btn:hover,.chip-btn.open{background:var(--hover);}
.time{font-size:12px;font-variant-numeric:tabular-nums;color:var(--muted);padding:0 4px;letter-spacing:.01em;}
.time b{color:var(--ink);font-weight:600;}
.anchor{position:relative;display:inline-flex;align-items:center;}
.popover{position:absolute;right:0;bottom:44px;min-width:104px;padding:6px;border-radius:18px;display:flex;flex-direction:column;gap:2px;z-index:12;opacity:0;transform:translateY(6px) scale(.96);pointer-events:none;transition:opacity .18s ease,transform .2s cubic-bezier(.22,1,.36,1);}
.popover.open{opacity:1;transform:translateY(0) scale(1);pointer-events:auto;}
.popover button{justify-content:space-between;width:100%;padding:7px 11px;font-size:12.5px;border-radius:11px;white-space:nowrap;gap:14px;}
.popover button.sel{color:var(--accent-ink);background:var(--accent-wash);font-weight:700;}
.vol-pop{position:absolute;left:50%;bottom:44px;width:44px;height:142px;padding:12px 0;border-radius:999px;display:flex;flex-direction:column;align-items:center;justify-content:space-between;z-index:12;opacity:0;transform:translateX(-50%) translateY(6px) scale(.95);pointer-events:none;transition:opacity .18s ease,transform .2s cubic-bezier(.22,1,.36,1);}
.vol-pop.open{opacity:1;transform:translateX(-50%) translateY(0) scale(1);pointer-events:auto;}
.vol-rail-wrap{position:relative;width:30px;flex:1;display:flex;justify-content:center;cursor:pointer;}
.vol-rail{position:relative;width:4px;height:100%;border-radius:999px;background:var(--track);}
.vol-fill{position:absolute;left:0;right:0;bottom:0;height:90%;border-radius:999px;background:var(--accent);}
.vol-thumb{position:absolute;left:50%;bottom:90%;width:12px;height:12px;border-radius:50%;background:#fff;box-shadow:0 1px 7px rgba(0,0,0,.35),0 0 0 1.5px color-mix(in srgb,var(--accent) 45%,transparent);transform:translate(-50%,50%);}
.vol-pct{font-size:10px;font-weight:600;font-variant-numeric:tabular-nums;color:var(--muted);margin-top:6px;}
.overlay{position:absolute;inset:0;z-index:5;display:none;align-items:center;justify-content:center;padding:24px;pointer-events:none;}
.overlay.show{display:flex;}
.card{pointer-events:auto;width:min(360px,calc(100% - 32px));border-radius:30px;padding:26px 28px;display:flex;flex-direction:column;align-items:center;text-align:center;gap:12px;}
.card-cover{width:112px;height:112px;border-radius:22px;object-fit:cover;box-shadow:0 16px 36px rgba(0,0,0,.36);display:none;}
.card-cover.show{display:block;}
.spinner{width:26px;height:26px;border-radius:50%;border:2.5px solid var(--track);border-top-color:var(--accent);animation:spin .78s linear infinite;}
@keyframes spin{to{transform:rotate(360deg);}}
.ov-title{font-size:16px;font-weight:700;line-height:1.35;max-width:100%;overflow:hidden;text-overflow:ellipsis;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;}
.ov-msg{font-size:12.5px;color:var(--muted);line-height:1.5;}
.action-pill{margin-top:4px;padding:9px 22px;border-radius:999px;background:var(--accent);color:#fff;font-size:13px;font-weight:600;box-shadow:0 8px 22px color-mix(in srgb,var(--accent) 42%,transparent);}
.action-pill:hover{background:color-mix(in srgb,var(--accent) 88%,#fff);}
</style>
</head>
<body>)HTML";
  html += R"HTML(
<div id="stage">
  <div class="resize-tl" data-edge="topleft"></div>
  <div class="resize-top" data-edge="top"></div>
  <div class="resize-tr" data-edge="topright"></div>
  <div id="backdrop"></div>
  <video id="v" playsinline autoplay preload="auto"></video>

  <div id="topbar" class="chrome">
    <div id="drag-zone"></div>
    <div id="song-pill" class="song-pill glass">
      <img id="pill-cover" class="pill-cover" alt="">
      <div id="pill-disc" class="pill-disc">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5.14v14l11-7-11-7z"/></svg>
      </div>
      <div class="meta">
        <div id="mv-title" class="title">正在加载 MV</div>
        <div id="mv-sub" class="sub">Aonia MV</div>
      </div>
    </div>
    <div class="win-pill glass">
      <button id="min-btn" class="win-btn" type="button" title="最小化">
        <svg width="13" height="13" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"><path d="M3.5 8h9"/></svg>
      </button>
      <button id="max-btn" class="win-btn" type="button" title="最大化">
        <svg id="max-ic" width="13" height="13" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.45" stroke-linejoin="round"><rect x="3.5" y="3.5" width="9" height="9" rx="2"/></svg>
      </button>
      <button id="close-btn" class="win-btn close" type="button" title="关闭">
        <svg width="13" height="13" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"><path d="M4 4l8 8M12 4l-8 8"/></svg>
      </button>
    </div>
  </div>

  <div id="hud" class="glass-pop"></div>

  <div id="loading" class="overlay show">
    <div class="card glass">
      <img id="load-cover" class="card-cover" alt="">
      <div class="spinner"></div>
      <div id="load-title" class="ov-title">正在加载 MV</div>
      <div id="load-sub" class="ov-msg">正在获取高清视频流...</div>
    </div>
  </div>

  <div id="error" class="overlay">
    <div class="card glass">
      <div class="ov-title">MV 暂时无法播放</div>
      <div id="err-msg" class="ov-msg"></div>
      <button id="retry-btn" class="action-pill" type="button">重试</button>
    </div>
  </div>

  <div id="dock-wrap" class="chrome">
    <div class="dock glass">
      <div id="seek-wrap" class="seek-wrap">
        <div id="seek-tip" class="seek-tip glass-pop">0:00</div>
        <div class="seek-track">
          <div id="seek-buf" class="seek-buf"></div>
          <div id="seek-fill" class="seek-fill"></div>
          <div id="seek-thumb" class="seek-thumb"></div>
        </div>
      </div>
      <div class="ctrl-row">
        <div class="group">
          <button id="play-btn" class="play-btn" type="button" title="播放 / 暂停 (Space)">
            <svg id="play-ic" width="16" height="16" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5.14v14l11-7-11-7z"/></svg>
          </button>
          <span id="time" class="time"><b>0:00</b> / 0:00</span>
        </div>
        <div class="group">
          <div class="anchor">
            <button id="res-btn" class="chip-btn" type="button" title="清晰度">1080P</button>
            <div id="res-menu" class="popover glass-pop"></div>
          </div>
          <div class="anchor">
            <button id="spd-btn" class="chip-btn" type="button" title="倍速">1x</button>
            <div id="spd-menu" class="popover glass-pop"></div>
          </div>
          <div id="vol-anchor" class="anchor">
            <button id="vol-btn" class="round-btn" type="button" title="音量 (M 静音)">
              <svg id="vol-ic" width="17" height="17" viewBox="0 0 24 24" fill="currentColor"><path d="M3 9v6h4l5 5V4L7 9H3zm13.5 3A4.5 4.5 0 0 0 14 7.97v8.05c1.48-.73 2.5-2.25 2.5-4.02zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z"/></svg>
            </button>
            <div id="vol-pop" class="vol-pop glass-pop">
              <div id="vol-rail-wrap" class="vol-rail-wrap">
                <div class="vol-rail">
                  <div id="vol-fill" class="vol-fill"></div>
                  <div id="vol-thumb" class="vol-thumb"></div>
                </div>
              </div>
              <div id="vol-pct" class="vol-pct">90%</div>
            </div>
          </div>
          <button id="fs-btn" class="round-btn" type="button" title="全屏 (F)">
            <svg id="fs-ic" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M8 3H5a2 2 0 0 0-2 2v3m18 0V5a2 2 0 0 0-2-2h-3m0 18h3a2 2 0 0 0 2-2v-3M3 16v3a2 2 0 0 0 2 2h3"/></svg>
          </button>
        </div>
      </div>
    </div>
  </div>
</div>
<script>)HTML";
  html += R"HTML(
(() => {
  const $ = id => document.getElementById(id);
  const stage = $('stage'), v = $('v'), backdrop = $('backdrop');
  const topbar = $('topbar'), dockWrap = $('dock-wrap'), hud = $('hud');
  const pillCover = $('pill-cover'), pillDisc = $('pill-disc');
  const loading = $('loading'), loadCover = $('load-cover'), loadTitle = $('load-title'), loadSub = $('load-sub');
  const errorBox = $('error'), errMsg = $('err-msg');
  const playBtn = $('play-btn'), playIc = $('play-ic'), timeEl = $('time');
  const seekWrap = $('seek-wrap'), seekTip = $('seek-tip'), seekBuf = $('seek-buf'), seekFill = $('seek-fill'), seekThumb = $('seek-thumb');
  const resBtn = $('res-btn'), resMenu = $('res-menu'), spdBtn = $('spd-btn'), spdMenu = $('spd-menu');
  const volBtn = $('vol-btn'), volIc = $('vol-ic'), volPop = $('vol-pop'), volRailWrap = $('vol-rail-wrap'), volFill = $('vol-fill'), volThumb = $('vol-thumb'), volPct = $('vol-pct');
  const fsBtn = $('fs-btn'), fsIc = $('fs-ic'), maxIc = $('max-ic');

  let currentMvId = '', resolutions = [], activeRes = 1080, dragging = false, volDragging = false;
  let hideTimer = null, hudTimer = null, volHideTimer = null;
  const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
  v.volume = 0.9;

  const post = msg => {
    if (window.chrome && window.chrome.webview) {
      window.chrome.webview.postMessage(JSON.stringify(msg));
    }
  };
  const fmt = s => {
    if (!isFinite(s) || s < 0) s = 0;
    const m = Math.floor(s / 60), r = Math.floor(s % 60);
    return m + ':' + (r < 10 ? '0' : '') + r;
  };
  const fmtSpeed = s => (Math.abs(s - Math.round(s)) < 0.001 ? Math.round(s) : s) + 'x';
  const fmtCount = n => {
    if (!n || n <= 0) return '';
    if (n >= 100000000) return (n / 100000000).toFixed(1) + '亿次播放';
    if (n >= 10000) return (n / 10000).toFixed(1) + '万次播放';
    return n + '次播放';
  };
  const showHud = text => {
    hud.textContent = text;
    hud.classList.add('show');
    clearTimeout(hudTimer);
    hudTimer = setTimeout(() => hud.classList.remove('show'), 1400);
  };
  const anyMenuOpen = () => resMenu.classList.contains('open') || spdMenu.classList.contains('open') || volPop.classList.contains('open');
  const closeMenus = () => {
    resMenu.classList.remove('open'); resBtn.classList.remove('open');
    spdMenu.classList.remove('open'); spdBtn.classList.remove('open');
    volPop.classList.remove('open');
  };
  const showChrome = () => {
    stage.classList.remove('idle');
    topbar.classList.remove('hidden');
    dockWrap.classList.remove('hidden');
    clearTimeout(hideTimer);
    if (!v.paused && !dragging && !volDragging && !anyMenuOpen()) {
      hideTimer = setTimeout(() => {
        if (!v.paused && !dragging && !volDragging && !anyMenuOpen()) {
          topbar.classList.add('hidden');
          dockWrap.classList.add('hidden');
          stage.classList.add('idle');
        }
      }, 1800);
    }
  };
  const syncPlayIcon = () => {
    playIc.innerHTML = v.paused
      ? '<path d="M8 5.14v14l11-7-11-7z"/>'
      : '<path d="M6.5 5.2h3.6v13.6H6.5zm7.4 0h3.6v13.6h-3.6z"/>';
  };
  const syncVolUi = () => {
    const level = v.muted ? 0 : v.volume;
    const pct = Math.round(level * 100);
    volFill.style.height = pct + '%';
    volThumb.style.bottom = pct + '%';
    volPct.textContent = pct + '%';
    if (level <= 0.001) {
      volIc.innerHTML = '<path d="M16.5 12A4.5 4.5 0 0 0 14 7.97v2.21l2.45 2.45c.03-.2.05-.41.05-.63zm2.5 0c0 .94-.2 1.82-.54 2.64l1.51 1.51A8.8 8.8 0 0 0 21 12c0-4.28-2.99-7.86-7-8.77v2.06c2.89.86 5 3.54 5 6.71zM4.27 3 3 4.27 7.73 9H3v6h4l5 5v-6.73l4.25 4.25c-.67.52-1.42.93-2.25 1.18v2.06a8.99 8.99 0 0 0 3.69-1.81L19.73 21 21 19.73 4.27 3zM12 4 9.91 6.09 12 8.18V4z"/>';
    } else if (level < 0.5) {
      volIc.innerHTML = '<path d="M5 9v6h4l5 5V4L9 9H5zm11.5 3A4.5 4.5 0 0 0 14 7.97v8.05c1.48-.73 2.5-2.25 2.5-4.02z"/>';
    } else {
      volIc.innerHTML = '<path d="M3 9v6h4l5 5V4L7 9H3zm13.5 3A4.5 4.5 0 0 0 14 7.97v8.05c1.48-.73 2.5-2.25 2.5-4.02zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z"/>';
    }
  };
  const syncFsIcon = () => {
    const full = Boolean(document.fullscreenElement);
    fsIc.innerHTML = full
      ? '<path d="M8 3v3a2 2 0 0 1-2 2H3m18 0h-3a2 2 0 0 1-2-2V3m0 18v-3a2 2 0 0 1 2-2h3M3 16h3a2 2 0 0 1 2 2v3"/>'
      : '<path d="M8 3H5a2 2 0 0 0-2 2v3m18 0V5a2 2 0 0 0-2-2h-3m0 18h3a2 2 0 0 0 2-2v-3M3 16v3a2 2 0 0 0 2 2h3"/>';
  };
  const syncProgress = () => {
    const dur = isFinite(v.duration) && v.duration > 0 ? v.duration : 0;
    const cur = isFinite(v.currentTime) ? v.currentTime : 0;
    const pct = dur > 0 ? Math.min(100, Math.max(0, (cur / dur) * 100)) : 0;
    seekFill.style.width = pct + '%';
    seekThumb.style.left = pct + '%';
    timeEl.innerHTML = '<b>' + fmt(cur) + '</b> / ' + fmt(dur);
    if (dur > 0 && v.buffered.length > 0) {
      const end = v.buffered.end(v.buffered.length - 1);
      seekBuf.style.width = Math.min(100, (end / dur) * 100) + '%';
    }
  };
  const renderResMenu = () => {
    resBtn.textContent = activeRes + 'P';
    resBtn.style.display = resolutions.length > 0 ? 'inline-flex' : 'none';
    resMenu.innerHTML = '';
    resolutions.forEach(r => {
      const b = document.createElement('button');
      b.type = 'button';
      b.innerHTML = '<span>' + r + 'P</span><span>' + (r === activeRes ? '✓' : '') + '</span>';
      if (r === activeRes) b.classList.add('sel');
      b.onclick = () => {
        closeMenus();
        if (r === activeRes || !currentMvId) return;
        showHud('正在切换 ' + r + 'P');
        post({ type: 'resolution', mvId: currentMvId, resolution: r });
      };
      resMenu.appendChild(b);
    });
  };
  const renderSpeedMenu = () => {
    spdBtn.textContent = fmtSpeed(v.playbackRate);
    spdMenu.innerHTML = '';
    speeds.forEach(s => {
      const label = fmtSpeed(s);
      const b = document.createElement('button');
      b.type = 'button';
      const sel = Math.abs(v.playbackRate - s) < 0.01;
      b.innerHTML = '<span>' + label + '</span><span>' + (sel ? '✓' : '') + '</span>';
      if (sel) b.classList.add('sel');
      b.onclick = () => {
        v.playbackRate = s;
        renderSpeedMenu();
        closeMenus();
        showHud('倍速 ' + label);
      };
      spdMenu.appendChild(b);
    });
  };
  syncVolUi();
  renderSpeedMenu();)HTML";
  html += R"HTML(

  const togglePlay = () => { if (v.paused) v.play().catch(() => {}); else v.pause(); };
  const toggleFs = () => {
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    else document.documentElement.requestFullscreen().catch(() => {});
  };
  const seekAt = clientX => {
    const rect = seekWrap.getBoundingClientRect();
    const ratio = Math.min(1, Math.max(0, (clientX - rect.left) / Math.max(1, rect.width)));
    if (isFinite(v.duration) && v.duration > 0) {
      v.currentTime = ratio * v.duration;
      syncProgress();
    }
  };
  const setVolAt = clientY => {
    const rect = volRailWrap.getBoundingClientRect();
    const ratio = Math.min(1, Math.max(0, (rect.bottom - clientY) / Math.max(1, rect.height)));
    v.muted = false;
    v.volume = ratio;
    syncVolUi();
  };

  $('min-btn').onclick = () => post({ type: 'minimize' });
  $('max-btn').onclick = () => post({ type: 'maximize' });
  $('close-btn').onclick = () => post({ type: 'close' });
  const startDrag = e => {
    if (e.button !== 0 || e.target.closest('button')) return;
    if (e.detail === 2) { post({ type: 'maximize' }); return; }
    post({ type: 'drag' });
  };
  $('drag-zone').onmousedown = startDrag;
  $('song-pill').onmousedown = startDrag;
  document.querySelectorAll('[data-edge]').forEach(el => {
    el.onmousedown = e => { if (e.button === 0) post({ type: 'resize', edge: el.dataset.edge }); };
  });

  playBtn.onclick = togglePlay;
  v.onclick = () => { closeMenus(); togglePlay(); showHud(v.paused ? '已暂停' : '继续播放'); };
  v.ondblclick = () => { closeMenus(); toggleFs(); };
  fsBtn.onclick = () => { closeMenus(); toggleFs(); };
  resBtn.onclick = e => {
    e.stopPropagation();
    const willOpen = !resMenu.classList.contains('open');
    closeMenus();
    if (willOpen) { resMenu.classList.add('open'); resBtn.classList.add('open'); }
    showChrome();
  };
  spdBtn.onclick = e => {
    e.stopPropagation();
    const willOpen = !spdMenu.classList.contains('open');
    closeMenus();
    if (willOpen) { spdMenu.classList.add('open'); spdBtn.classList.add('open'); }
    showChrome();
  };
  const openVol = () => { clearTimeout(volHideTimer); resMenu.classList.remove('open'); spdMenu.classList.remove('open'); volPop.classList.add('open'); showChrome(); };
  const closeVolSoon = () => { clearTimeout(volHideTimer); if (!volDragging) volHideTimer = setTimeout(() => { if (!volDragging) volPop.classList.remove('open'); }, 220); };
  $('vol-anchor').onmouseenter = openVol;
  $('vol-anchor').onmouseleave = closeVolSoon;
  volBtn.onclick = e => { e.stopPropagation(); v.muted = !v.muted; syncVolUi(); showHud(v.muted ? '已静音' : '音量 ' + Math.round(v.volume * 100) + '%'); };
  volRailWrap.onpointerdown = e => { e.stopPropagation(); volDragging = true; volRailWrap.setPointerCapture(e.pointerId); setVolAt(e.clientY); };
  volRailWrap.onpointermove = e => { if (volDragging) setVolAt(e.clientY); };
  volRailWrap.onpointerup = e => { if (!volDragging) return; volDragging = false; volRailWrap.releasePointerCapture(e.pointerId); showChrome(); };

  $('retry-btn').onclick = () => {
    if (!currentMvId) return;
    errorBox.classList.remove('show');
    loading.classList.add('show');
    post({ type: 'retry', mvId: currentMvId });
  };

  seekWrap.onpointerdown = e => {
    dragging = true;
    seekWrap.classList.add('dragging');
    seekWrap.setPointerCapture(e.pointerId);
    seekAt(e.clientX);
    showChrome();
  };
  seekWrap.onpointermove = e => {
    const rect = seekWrap.getBoundingClientRect();
    const ratio = Math.min(1, Math.max(0, (e.clientX - rect.left) / Math.max(1, rect.width)));
    if (isFinite(v.duration) && v.duration > 0) {
      seekTip.textContent = fmt(ratio * v.duration);
      seekTip.style.left = (ratio * 100) + '%';
      seekTip.classList.add('show');
    }
    if (dragging) seekAt(e.clientX);
  };
  seekWrap.onpointerleave = () => { if (!dragging) seekTip.classList.remove('show'); };
  seekWrap.onpointerup = e => {
    if (!dragging) return;
    dragging = false;
    seekWrap.classList.remove('dragging');
    seekTip.classList.remove('show');
    seekWrap.releasePointerCapture(e.pointerId);
    showChrome();
  };

  stage.onmousemove = showChrome;
  stage.onclick = e => { if (!e.target.closest('.anchor')) closeMenus(); };
  stage.onwheel = e => {
    const next = Math.min(1, Math.max(0, v.volume + (e.deltaY < 0 ? 0.06 : -0.06)));
    v.muted = false;
    v.volume = next;
    syncVolUi();
    showHud('音量 ' + Math.round(next * 100) + '%');
  };
  document.onfullscreenchange = () => { syncFsIcon(); showChrome(); };
  document.onkeydown = e => {
    if (e.code === 'Space') { e.preventDefault(); togglePlay(); showChrome(); showHud(v.paused ? '已暂停' : '继续播放'); }
    else if (e.code === 'ArrowRight') { e.preventDefault(); v.currentTime = Math.min(v.duration || 0, v.currentTime + 5); syncProgress(); showChrome(); showHud('快进 5 秒'); }
    else if (e.code === 'ArrowLeft') { e.preventDefault(); v.currentTime = Math.max(0, v.currentTime - 5); syncProgress(); showChrome(); showHud('后退 5 秒'); }
    else if (e.code === 'ArrowUp') { e.preventDefault(); v.muted = false; v.volume = Math.min(1, v.volume + 0.08); syncVolUi(); showHud('音量 ' + Math.round(v.volume * 100) + '%'); }
    else if (e.code === 'ArrowDown') { e.preventDefault(); v.muted = false; v.volume = Math.max(0, v.volume - 0.08); syncVolUi(); showHud('音量 ' + Math.round(v.volume * 100) + '%'); }
    else if (e.key === 'm' || e.key === 'M') { v.muted = !v.muted; syncVolUi(); showHud(v.muted ? '已静音' : '音量 ' + Math.round(v.volume * 100) + '%'); }
    else if (e.key === 'f' || e.key === 'F') { toggleFs(); }
    else if (e.key === 'Escape') { closeMenus(); }
  };

  v.addEventListener('play', () => { syncPlayIcon(); showChrome(); });
  v.addEventListener('pause', () => { syncPlayIcon(); showChrome(); });
  v.addEventListener('timeupdate', syncProgress);
  v.addEventListener('progress', syncProgress);
  v.addEventListener('loadedmetadata', syncProgress);
  v.addEventListener('loadeddata', () => { v.classList.add('ready'); loading.classList.remove('show'); backdrop.classList.remove('show'); });
  v.addEventListener('waiting', () => showHud('缓冲中...'));
  v.addEventListener('error', () => {
    loading.classList.remove('show');
    errMsg.textContent = '视频流加载失败，可能是网络波动或清晰度暂不可用';
    errorBox.classList.add('show');
  });

  const applyTheme = p => {
    if (p.accent) document.documentElement.style.setProperty('--accent', p.accent);
    if (typeof p.dark === 'boolean') document.documentElement.dataset.theme = p.dark ? 'dark' : 'light';
  };
  const applyCover = cover => {
    if (cover) {
      backdrop.style.backgroundImage = 'url("' + cover.replace(/"/g, '%22') + '")';
      backdrop.classList.add('show');
      loadCover.src = cover;
      loadCover.classList.add('show');
      pillCover.src = cover;
      pillCover.classList.add('show');
      pillDisc.classList.add('hide');
      v.poster = cover;
    } else {
      backdrop.classList.remove('show');
      loadCover.classList.remove('show');
      pillCover.classList.remove('show');
      pillDisc.classList.remove('hide');
      v.removeAttribute('poster');
    }
  };

  window.__aoniaMv = {
    setWindowState(s) {
      if (!s) return;
      stage.classList.toggle('maximized', Boolean(s.maximized));
      stage.classList.toggle('fullscreen', Boolean(s.fullscreen));
      maxIc.innerHTML = s.maximized
        ? '<rect x="3" y="5" width="7.5" height="7.5" rx="1.6"/><path d="M5.5 5V4.1A1.6 1.6 0 0 1 7.1 2.5h4.8a1.6 1.6 0 0 1 1.6 1.6v4.8a1.6 1.6 0 0 1-1.6 1.6H11"/>'
        : '<rect x="3.5" y="3.5" width="9" height="9" rx="2"/>';
    },
    setLoading(p) {
      applyTheme(p);
      currentMvId = p.mvId || '';
      resolutions = [];
      renderResMenu();
      v.pause();
      v.removeAttribute('src');
      v.load();
      v.classList.remove('ready');
      $('mv-title').textContent = p.title || '正在加载 MV';
      $('mv-sub').textContent = p.artist || 'Aonia MV';
      loadTitle.textContent = p.title || '正在加载 MV';
      loadSub.textContent = (p.artist ? p.artist + ' · ' : '') + '正在获取高清视频流...';
      applyCover(p.cover || '');
      errorBox.classList.remove('show');
      loading.classList.add('show');
      showChrome();
    },
    load(p) {
      applyTheme(p);
      currentMvId = p.mvId || currentMvId;
      resolutions = Array.isArray(p.resolutions) ? p.resolutions : [];
      activeRes = p.resolution || (resolutions[0] || 1080);
      renderResMenu();
      $('mv-title').textContent = p.title || 'MV';
      const metaParts = [p.artist, p.publishTime, fmtCount(p.playCount)].filter(Boolean);
      $('mv-sub').textContent = metaParts.join(' · ') || 'Aonia MV';
      applyCover(p.cover || '');
      errorBox.classList.remove('show');
      loading.classList.add('show');
      v.classList.remove('ready');
      v.src = p.url;
      v.load();
      v.play().catch(() => {});
      showChrome();
    },
    setStream(p) {
      if (!p || !p.url) return;
      if (p.mvId && currentMvId && p.mvId !== currentMvId) return;
      const keepTime = isFinite(v.currentTime) ? v.currentTime : 0;
      const keepRate = v.playbackRate || 1.0;
      const wasPaused = v.paused;
      activeRes = p.resolution || activeRes;
      renderResMenu();
      const onReady = () => {
        v.removeEventListener('loadedmetadata', onReady);
        if (keepTime > 0 && isFinite(v.duration) && keepTime < v.duration) {
          v.currentTime = keepTime;
        }
        v.playbackRate = keepRate;
        if (!wasPaused) v.play().catch(() => {});
        showHud('已切换至 ' + activeRes + 'P');
      };
      v.addEventListener('loadedmetadata', onReady);
      v.src = p.url;
      v.load();
    },
    setError(p) {
      loading.classList.remove('show');
      errMsg.textContent = (p && p.message) || '暂时无法获取该 MV 的播放地址';
      errorBox.classList.add('show');
      showChrome();
    }
  };
})();
</script>
</body>
</html>)HTML";
  return html;
}

}  // namespace aonia
