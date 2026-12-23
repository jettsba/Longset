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

  // The stream does not always win against a video that is drawn, against one that is not it
  // does. So the picture goes whenever nobody sees it: behind a cover or a record, on another
  // Space, with the window closed. The sound goes on, and ads stay in view for their skip button.
  const style = document.createElement("style");
  style.textContent = `
    html[data-longset-unseen] #movie_player video,
    html[data-longset-covered] #movie_player:not(.ad-showing) video { visibility: hidden !important; }`;
  // Covered until the app says otherwise, or the page shows up while it loads.
  let isCovered = true;
  const follow = () => {
    const root = document.documentElement;
    if (!root) return;
    if (!style.isConnected) root.append(style);
    root.toggleAttribute("data-longset-unseen", document.hidden);
    root.toggleAttribute("data-longset-covered", isCovered);
  };
  window.longsetCover = (covered) => {
    isCovered = covered;
    follow();
  };
  document.addEventListener("visibilitychange", follow);
  document.addEventListener("DOMContentLoaded", follow);
  follow();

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
      // WebKit prefers a video that has a picture and sits in the player, so it gets one, black.
      const canvas = document.createElement("canvas");
      const paint = canvas.getContext("2d");
      const stream = canvas.captureStream();
      // The stream only carries what is painted after it was made.
      setInterval(() => paint.fillRect(0, 0, canvas.width, canvas.height), 1000);
      stream.addTrack(output.stream.getAudioTracks()[0]);
      decoy = document.createElement("video");
      decoy.playsInline = true;
      decoy.srcObject = stream;
      // Under the real one. After it in the page, whoever looks for a video has to find that one.
      decoy.style.cssText = "position:absolute;inset:0;z-index:-1;visibility:visible!important;pointer-events:none";
    }
    const video = document.querySelector("#movie_player video");
    if (video && video !== decoy && decoy.parentNode !== video.parentNode) video.after(decoy);
    context.resume();
    decoy.play().catch(() => {});
  };
})();
