#include "../runner/mv_player_security.h"

#include <cstdlib>
#include <iostream>
#include <string>

namespace {

void Check(bool ok, const char* message) {
  if (!ok) {
    std::cerr << message << '\n';
    std::exit(EXIT_FAILURE);
  }
}

void TestMediaUrlValidation() {
  using aonia::IsAllowedMvMediaUrl;

  Check(IsAllowedMvMediaUrl(
            L"http://vodkgeyttp8.vod.126.net/cloudmusic/abc/video.mp4?wsSecret=1"),
        "official NetEase VOD HTTP URL should be allowed");
  Check(IsAllowedMvMediaUrl(
            L"https://vodkgeyttp9c.vod.126.net:443/cloudmusic/xyz.mp4"),
        "official NetEase VOD HTTPS URL with port 443 should be allowed");
  Check(IsAllowedMvMediaUrl(L"https://p1.music.126.net/cover.jpg"),
        "official cover image URL should be allowed");
  Check(IsAllowedMvMediaUrl(L"https://music.163.com/mv?id=12345"),
        "music.163.com should be allowed");

  Check(!IsAllowedMvMediaUrl(L"https://evil.example.com/video.mp4"),
        "third-party host must be rejected");
  Check(!IsAllowedMvMediaUrl(L"https://126.net.evil.com/video.mp4"),
        "suffix spoofed domain must be rejected");
  Check(!IsAllowedMvMediaUrl(L"https://user@vod.126.net/video.mp4"),
        "userinfo in URL must be rejected");
  Check(!IsAllowedMvMediaUrl(L"https://vod.126.net:8443/video.mp4"),
        "non-standard port must be rejected");
  Check(!IsAllowedMvMediaUrl(L"javascript:alert(1)"),
        "javascript scheme must be rejected");
  Check(!IsAllowedMvMediaUrl(L"file:///C:/Windows/win.ini"),
        "file scheme must be rejected");
}

void TestEscapingAndHtml() {
  Check(aonia::SanitizeAccentHex("#ff3366") == "#ff3366",
        "valid accent hex should pass through");
  Check(aonia::SanitizeAccentHex("#123456;background:red") == "#e11d48",
        "invalid accent hex must fall back safely");

  const std::string escaped =
      aonia::EscapeJsonString("A\"B\\C</script>\n<tag>&");
  Check(escaped.find("</script>") == std::string::npos,
        "closing script tag must be escaped");
  Check(escaped.find("\\u003c\\/script\\u003e") != std::string::npos,
        "expected safe JSON-escaped script sequence");
  Check(escaped.find("\\n") != std::string::npos,
        "newline must be escaped");

  const std::string html = aonia::BuildMvPlayerHtml("#2563eb", true);
  Check(html.find("--accent:#2563eb;") != std::string::npos,
        "sanitized accent color should be embedded in CSS");
  Check(html.find("data-theme=\"dark\"") != std::string::npos,
        "dark theme attribute must be set");
  Check(html.find("window.__aoniaMv") != std::string::npos,
        "HTML player must expose __aoniaMv bridge");
  Check(html.find("<video id=\"v\"") != std::string::npos,
        "HTML player must contain video element");
  Check(html.find("type=\"range\"") == std::string::npos,
        "player should use custom Aonia vertical volume slider, not raw range input");

  const std::string light_html = aonia::BuildMvPlayerHtml("#e11d48", false);
  Check(light_html.find("data-theme=\"light\"") != std::string::npos,
        "light theme attribute must be set");
  Check(html.find("--glass-bg:rgba(14,16,22,.24);") != std::string::npos,
        "MV overlay chrome should stay ultra-translucent so video is not obscured");
  Check(html.find("#dock-wrap{bottom:0;padding:8px 16px 12px;display:flex;justify-content:center;background:none;") != std::string::npos,
        "MV bottom dock wrapper should avoid heavy opaque gradient curtains");
}

}  // namespace

int main() {
  TestMediaUrlValidation();
  TestEscapingAndHtml();
  return EXIT_SUCCESS;
}
