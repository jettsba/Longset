(() => {
  if (location.hostname !== "www.youtube.com") return;

  const style = document.createElement("style");
  style.textContent = `/*CSS*/`;
  document.documentElement.append(style);

  const post = (message) => window.webkit.messageHandlers.bridge.postMessage(message);
  const player = () => document.querySelector("#movie_player");
  const media = () => player()?.querySelector("video");
  const isAd = () => player()?.classList.contains("ad-showing") ?? false;
  const videoID = () => player()?.getVideoData?.()?.video_id ?? "";

  let bound = null;
  let described = "";

  const report = () => {
    const video = media();
    if (!video || !player()?.getPlayerState) return;
    post({
      type: "state",
      id: videoID(),
      ad: isAd(),
      time: video.currentTime,
      duration: Number.isFinite(video.duration) ? video.duration : 0,
      paused: video.paused,
      stalled: !video.paused && video.readyState < 3,
    });
  };

  // Chapters YouTube itself knows about, for videos with no list in the description.
  const pageChapters = () => {
    const found = [];
    const walk = (node) => {
      if (!node || typeof node !== "object") return;
      const item = node.macroMarkersListItemRenderer;
      if (item) {
        const title = item.title?.simpleText ?? item.title?.runs?.map((run) => run.text).join("");
        const start = item.onTap?.watchEndpoint?.startTimeSeconds;
        if (title && start !== undefined) found.push({ title, start: Number(start) });
      }
      for (const key in node) walk(node[key]);
    };
    walk(window.ytInitialData?.engagementPanels);
    return found;
  };

  const describe = () => {
    const response = player()?.getPlayerResponse?.() ?? window.ytInitialPlayerResponse;
    const status = response?.playabilityStatus;
    if (status && status.status !== "OK") {
      const key = `error:${status.status}`;
      if (described === key) return;
      described = key;
      post({ type: "error", reason: status.reason ?? status.status });
      return;
    }
    const details = response?.videoDetails;
    if (!details || described === details.videoId) return;
    described = details.videoId;
    post({
      type: "details",
      id: details.videoId,
      title: details.title ?? "",
      channel: details.author ?? "",
      duration: Number(details.lengthSeconds) || 0,
      live: !!details.isLive,
      description: details.shortDescription ?? "",
      chapters: pageChapters(),
    });
  };

  let loudness;

  const bind = () => {
    const video = media();
    if (!video || video === bound) return;
    bound = video;
    for (const name of ["playing", "pause", "waiting", "seeked", "durationchange", "timeupdate"]) {
      video.addEventListener(name, report);
    }
    video.addEventListener("ended", () => {
      if (!isAd()) post({ type: "ended", id: videoID() });
    });
  };

  // Long mixes run into "Video paused. Continue watching?" after a few idle hours.
  const stayAwake = () => {
    window._lact = Date.now();
    const dialog = document.querySelector("yt-confirm-dialog-renderer");
    if (dialog?.offsetParent) dialog.querySelector("#confirm-button button, #confirm-button")?.click();
  };

  setInterval(() => {
    bind();
    describe();
    stayAwake();
    report();
  }, 1000);

  window.longset = {
    play: () => player()?.playVideo(),
    pause: () => player()?.pauseVideo(),
    seek: (time) => player()?.seekTo(time, true),
    volume: (value) => {
      player()?.unMute?.();
      player()?.setVolume?.(value);
    },
    // On the element itself, YouTube would remember its own volume for the next time.
    fade: (level) => {
      const video = media();
      if (!video) return;
      loudness ??= video.volume;
      video.volume = loudness * level;
    },
    quality: (level) => player()?.setPlaybackQualityRange?.(level, level),
  };
})();
