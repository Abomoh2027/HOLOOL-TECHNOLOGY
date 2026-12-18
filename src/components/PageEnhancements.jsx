"use client";

import { useEffect, useState } from "react";

/**
 * Small client-only enhancements: back-to-top button and a scrolled-header state.
 * Renders nothing on the server beyond the (initially hidden) button.
 */
export default function PageEnhancements() {
  const [visible, setVisible] = useState(false);

  useEffect(() => {
    const header = () => document.querySelector(".site-header");
    let ticking = false;

    const update = () => {
      ticking = false;
      const y = window.scrollY || 0;
      setVisible(y > 700);
      const el = header();
      if (el) el.classList.toggle("is-scrolled", y > 8);
    };

    const onScroll = () => {
      if (ticking) return;
      ticking = true;
      window.requestAnimationFrame(update);
    };

    update();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);

  const goTop = () => {
    const reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    window.scrollTo({ top: 0, behavior: reduce ? "auto" : "smooth" });
  };

  return (
    <button
      type="button"
      className={visible ? "back-to-top visible" : "back-to-top"}
      aria-label="العودة إلى أعلى الصفحة"
      tabIndex={visible ? 0 : -1}
      onClick={goTop}
    >
      ↑
    </button>
  );
}
