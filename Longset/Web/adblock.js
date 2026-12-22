// Takes the ads out of what YouTube tells its player, so there is nothing left to show.
(() => {
  if (location.hostname !== "www.youtube.com") return;

  const keys = ["adPlacements", "adSlots", "playerAds", "adBreakHeartbeatParams"];
  const clean = (data) => {
    if (!data || typeof data !== "object") return data;
    const parts = Array.isArray(data) ? data : [data];
    for (const part of parts) {
      for (const target of [part, part?.playerResponse]) {
        if (!target || typeof target !== "object") continue;
        for (const key of keys) if (key in target) delete target[key];
      }
    }
    return data;
  };

  // The first video comes inside the page, the rest is fetched.
  let initial;
  Object.defineProperty(window, "ytInitialPlayerResponse", {
    configurable: true,
    get: () => initial,
    set: (value) => { initial = clean(value); },
  });
  const parse = JSON.parse;
  JSON.parse = function (...input) { return clean(parse.apply(this, input)); };
  const json = Response.prototype.json;
  Response.prototype.json = function () { return json.call(this).then(clean); };

  // Whatever still slips through is silent and over at once.
  let silenced = null;
  setInterval(() => {
    const player = document.querySelector("#movie_player");
    const video = player?.querySelector("video");
    if (player?.classList.contains("ad-showing") && video) {
      video.muted = true;
      silenced = video;
      if (Number.isFinite(video.duration) && video.currentTime < video.duration - 0.2) video.currentTime = video.duration;
      player.querySelector(".ytp-skip-ad-button, .ytp-ad-skip-button-modern, .ytp-ad-skip-button")?.click();
    } else if (silenced) {
      silenced.muted = false;
      silenced = null;
    }
  }, 200);
})();
