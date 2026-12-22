// Keeps the page out of Control Center, the app has an entry of its own there.
//
// WebKit has no switch for that and publishes whatever plays. But when the main
// media of a page is a live stream with no Media Session behind it, a call that is,
// it publishes nothing at all. So a silent stream takes that place, unseen under the video.
(() => {
  if (location.hostname !== "www.youtube.com") return;

  // WebKit looks for the stream only once the session exists. YouTube gets one that does nothing.
  void navigator.mediaSession?.playbackState;
  Object.defineProperty(navigator, "mediaSession", {
    value: { metadata: null, playbackState: "none", setActionHandler() {}, setPositionState() {} },
  });

  let decoy, context;

  // The main one is the last one the user has touched, so this has to come after every
  // play, and from the app: calls from there count as the user's.
  window.longsetHush = (playing) => {
    if (!playing) {
      decoy?.pause();
      context?.suspend();
      return;
    }
    if (!decoy) {
      context = new AudioContext();
      const output = context.createMediaStreamDestination();
      const silence = context.createConstantSource();
      silence.offset.value = 0;
      silence.connect(output);
      silence.start();
      decoy = document.createElement("video");
      // Large enough for WebKit to take it seriously.
      decoy.style.cssText = "position:fixed;top:0;left:0;width:640px;height:480px;z-index:-1;opacity:0;visibility:visible;pointer-events:none";
      decoy.srcObject = output.stream;
      document.body.append(decoy);
    }
    context.resume();
    decoy.play().catch(() => {});
  };
})();
