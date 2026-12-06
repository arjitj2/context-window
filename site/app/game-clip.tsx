"use client";

import { useEffect, useRef } from "react";

/* A quick game's looping clip (public/games/<name>.mp4, made by scripts/render-game-clips.sh), shown as its
   poster until it plays. With a mouse on a wide screen it plays while the pointer is over the game's card;
   on touch or narrow screens, while the card is in view. With reduced motion it stays on the poster. */

const HOVER = "(hover: hover) and (pointer: fine) and (min-width: 861px)";
const REDUCED = "(prefers-reduced-motion: reduce)";

export function GameClip({ clip, poster, label }: { clip: string; poster: string; label: string }) {
  const ref = useRef<HTMLVideoElement>(null);

  useEffect(() => {
    const video = ref.current;
    const card = video?.closest("li");
    if (!video || !card) return;
    const hover = window.matchMedia(HOVER);
    const reduced = window.matchMedia(REDUCED);

    const play = () => {
      if (reduced.matches) return;
      video.play().catch(() => {});
    };
    // Back to the first frame, which is the poster, so a card at rest always looks the same.
    const stop = () => {
      video.pause();
      if (video.readyState > 0) video.currentTime = 0;
    };

    let undo = () => {};
    const setUp = () => {
      undo();
      stop();
      if (reduced.matches) {
        undo = () => {};
      } else if (hover.matches) {
        card.addEventListener("mouseenter", play);
        card.addEventListener("mouseleave", stop);
        undo = () => {
          card.removeEventListener("mouseenter", play);
          card.removeEventListener("mouseleave", stop);
        };
      } else {
        const seen = new IntersectionObserver(
          ([entry]) => (entry.isIntersecting ? play() : stop()),
          { threshold: 0.6 },
        );
        seen.observe(video);
        undo = () => seen.disconnect();
      }
    };

    setUp();
    hover.addEventListener("change", setUp);
    reduced.addEventListener("change", setUp);
    return () => {
      undo();
      hover.removeEventListener("change", setUp);
      reduced.removeEventListener("change", setUp);
    };
  }, []);

  return (
    <video
      ref={ref}
      className="game-shot"
      src={clip}
      poster={poster}
      width={576}
      height={252}
      muted
      loop
      playsInline
      preload="none"
      aria-label={label}
    />
  );
}
