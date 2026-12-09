'use strict';
(() => {
  const send = value => window.chrome?.webview
    ? window.chrome.webview.postMessage(value)
    : window.AoniaFingerprint.complete(value);
  const used = new Set();
  let pending = Promise.resolve();
  window.matchPlayback = packet => {
    const colon = packet.indexOf(':');
    const seconds = Number(packet.slice(0, colon));
    if ((seconds !== 8 && seconds !== 15) || used.has(seconds)) return;
    used.add(seconds);
    const encoded = packet.slice(colon + 1);
    pending = pending.then(async () => { try {
      const bytes = Uint8Array.from(atob(encoded), character => character.charCodeAt(0));
      const sampleCount = seconds * 8000;
      if (bytes.length !== sampleCount * 2) throw new RangeError('PCM length');
      const view = new DataView(bytes.buffer);
      const samples = new Float32Array(sampleCount);
      let peak = 0;
      for (let index = 0; index < samples.length; ++index) {
        samples[index] = view.getInt16(index * 2, true) / 32768;
        peak = Math.max(peak, Math.abs(samples[index]));
      }
      if (peak < .0006) {
        if (seconds === 15) send('!silence');
        return;
      }
      if (peak < .55) {
        const gain = Math.min(.7 / peak, 12);
        for (let index = 0; index < samples.length; ++index) {
          samples[index] = Math.max(-1, Math.min(1, samples[index] * gain));
        }
      }
      send(`${seconds}:${await GenerateFP(samples)}`);
    } catch { if (seconds === 15) send('!fingerprint'); } });
  };
  window.chrome?.webview?.addEventListener('message', event => window.matchPlayback(event.data));
  send('!ready');
})();
