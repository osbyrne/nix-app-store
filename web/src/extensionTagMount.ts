import { Effect } from "effect";
import { Component, Mount } from "effect/ui";
import { ExtensionPhysics } from "./extensionPhysics";

const DESKTOP_MEDIA = "(min-width: 721px)";
const REDUCED_MOTION_MEDIA = "(prefers-reduced-motion: reduce)";
const DRAG_THRESHOLD_PX = 6;
const TAG_RIGHT_GAP_MIN = 16;
const TAG_RIGHT_GAP_MAX = 32;

const rightGapForViewport = (viewportWidth: number): number =>
  Math.min(TAG_RIGHT_GAP_MAX, Math.max(TAG_RIGHT_GAP_MIN, viewportWidth * 0.022));

/**
 * Attaches the 2D physics simulation and pointer drag interaction to the
 * desktop hanging extension tag. The element stays a normal anchor, so
 * keyboard activation and clicks keep working while dragging suppresses the
 * click that follows a drag gesture.
 */
export function attachExtensionTagPhysics(node: HTMLAnchorElement): () => void {
  const cord = node.firstElementChild as HTMLElement | null;
  const desktopQuery = window.matchMedia(DESKTOP_MEDIA);
  const reducedMotionQuery = window.matchMedia(REDUCED_MOTION_MEDIA);

  let physics: ExtensionPhysics | null = null;
  let rafId: number | null = null;
  let lastTimestamp = 0;
  let tagWidth = 0;
  let tagHeight = 0;

  let pointerId: number | null = null;
  let downX = 0;
  let downY = 0;
  let dragging = false;
  let suppressClick = false;
  let suppressClickTimer: number | null = null;

  const clearSuppressClickTimer = () => {
    if (suppressClickTimer !== null) {
      window.clearTimeout(suppressClickTimer);
      suppressClickTimer = null;
    }
  };

  const render = () => {
    if (!physics) return;
    const { x, y, angle } = physics.getState();
    const halfW = tagWidth / 2;
    const halfH = tagHeight / 2;

    node.style.transform = `translate3d(${x - halfW}px, ${y - halfH}px, 0) rotate(${angle}rad)`;

    if (!cord) return;

    // Draw the cord in the tag's local frame from the eyelet back to the
    // world-fixed anchor, so it stays connected as the tag rotates and springs.
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const relX = physics.anchorX - x;
    const relY = physics.anchorY - y;
    const localAnchorX = cos * relX + sin * relY;
    const localAnchorY = -sin * relX + cos * relY;

    const eyeX = halfW;
    const eyeY = halfH + physics.eyeletLocalY;
    const anchorBoxX = halfW + localAnchorX;
    const anchorBoxY = halfH + localAnchorY;
    const dx = anchorBoxX - eyeX;
    const dy = anchorBoxY - eyeY;
    const length = Math.hypot(dx, dy);
    const cordAngle = Math.atan2(dy, dx) - Math.PI / 2;

    cord.style.transform = `translate(${eyeX - 1}px, ${eyeY}px) rotate(${cordAngle}rad) scaleY(${length})`;
  };

  const cancelFrame = () => {
    if (rafId !== null) {
      window.cancelAnimationFrame(rafId);
      rafId = null;
    }
  };

  const tick = (timestamp: number) => {
    rafId = null;
    if (!physics || !desktopQuery.matches) return;
    if (lastTimestamp === 0) {
      lastTimestamp = timestamp;
    }
    const dt = (timestamp - lastTimestamp) / 1000;
    lastTimestamp = timestamp;
    physics.step(dt);
    render();
    rafId = window.requestAnimationFrame(tick);
  };

  const startLoop = () => {
    if (rafId !== null || !physics || !desktopQuery.matches) return;
    lastTimestamp = 0;
    rafId = window.requestAnimationFrame(tick);
  };

  const endActiveDrag = () => {
    if (dragging && physics) {
      physics.endDrag();
    }
    dragging = false;
    node.removeAttribute("data-dragging");
  };

  const deactivate = () => {
    cancelFrame();
    physics = null;
    lastTimestamp = 0;
    endActiveDrag();
    clearSuppressClickTimer();
    suppressClick = false;
    node.removeAttribute("style");
    node.removeAttribute("data-dragging");
    cord?.removeAttribute("style");
  };

  const activate = () => {
    deactivate();
    if (!desktopQuery.matches) return;

    const rect = node.getBoundingClientRect();
    if (rect.width < 1 || rect.height < 1) return;

    tagWidth = rect.width;
    tagHeight = rect.height;

    const anchorX = rect.left + rect.width / 2;
    const initialCenterY = rect.top + rect.height / 2;

    physics = new ExtensionPhysics({
      width: tagWidth,
      height: tagHeight,
      anchor: { x: anchorX, y: 0 },
      bounds: { width: window.innerWidth, height: window.innerHeight },
      initial: { x: anchorX, y: initialCenterY, angle: 0 },
    });

    // Switch from the static CSS hanging position to viewport coordinates the
    // simulation transforms directly.
    node.style.position = "absolute";
    node.style.left = "0px";
    node.style.top = "0px";
    node.style.right = "auto";
    if (cord) {
      cord.style.left = "0px";
      cord.style.top = "0px";
      cord.style.width = "2px";
      cord.style.height = "1px";
      cord.style.margin = "0";
      cord.style.transformOrigin = "1px 0px";
    }

    render();

    if (!reducedMotionQuery.matches) {
      // Playful wake-up: taps the right edge of the screen and swings back.
      physics.nudge(320, 40, 1.1);
    }

    startLoop();
  };

  const onResize = () => {
    if (!desktopQuery.matches) {
      if (physics || rafId !== null) deactivate();
      return;
    }
    if (!physics) {
      activate();
      return;
    }
    const viewportWidth = window.innerWidth;
    const viewportHeight = window.innerHeight;
    physics.setBounds(viewportWidth, viewportHeight);
    physics.setAnchor(viewportWidth - rightGapForViewport(viewportWidth) - tagWidth / 2, 0);
    render();
  };

  const onPointerDown = (event: PointerEvent) => {
    if (!physics || !desktopQuery.matches) return;
    if (event.pointerType === "mouse" && event.button !== 0) return;
    if (pointerId !== null) return;

    clearSuppressClickTimer();
    suppressClick = false;

    pointerId = event.pointerId;
    downX = event.clientX;
    downY = event.clientY;
    dragging = false;

    try {
      node.setPointerCapture(event.pointerId);
    } catch {
      // Pointer capture is best-effort; dragging still works while inside.
    }
  };

  const onPointerMove = (event: PointerEvent) => {
    if (!physics || pointerId !== event.pointerId) return;
    if (!dragging) {
      const distance = Math.hypot(event.clientX - downX, event.clientY - downY);
      if (distance < DRAG_THRESHOLD_PX) return;
      dragging = true;
      physics.beginDrag(downX, downY);
      node.setAttribute("data-dragging", "true");
    }
    physics.moveDrag(event.clientX, event.clientY);
    event.preventDefault();
  };

  const onPointerEnd = (event: PointerEvent) => {
    if (pointerId !== event.pointerId) return;

    if (dragging && physics) {
      physics.moveDrag(event.clientX, event.clientY);
      physics.endDrag();
      suppressClick = true;
      suppressClickTimer = window.setTimeout(() => {
        suppressClick = false;
        suppressClickTimer = null;
      }, 100);
    }
    dragging = false;
    pointerId = null;
    node.removeAttribute("data-dragging");

    try {
      if (node.hasPointerCapture(event.pointerId)) {
        node.releasePointerCapture(event.pointerId);
      }
    } catch {
      // Ignore capture release failures after a cancelled pointer.
    }
  };

  const onClickCapture = (event: MouseEvent) => {
    if (!suppressClick) return;
    suppressClick = false;
    clearSuppressClickTimer();
    event.preventDefault();
    event.stopImmediatePropagation();
  };

  const preventNativeDrag = (event: Event) => {
    event.preventDefault();
  };

  node.addEventListener("pointerdown", onPointerDown);
  node.addEventListener("pointermove", onPointerMove);
  node.addEventListener("pointerup", onPointerEnd);
  node.addEventListener("pointercancel", onPointerEnd);
  node.addEventListener("lostpointercapture", onPointerEnd);
  node.addEventListener("click", onClickCapture, true);
  node.addEventListener("dragstart", preventNativeDrag);
  window.addEventListener("resize", onResize, { passive: true });
  desktopQuery.addEventListener("change", onResize);

  activate();

  return () => {
    node.removeEventListener("pointerdown", onPointerDown);
    node.removeEventListener("pointermove", onPointerMove);
    node.removeEventListener("pointerup", onPointerEnd);
    node.removeEventListener("pointercancel", onPointerEnd);
    node.removeEventListener("lostpointercapture", onPointerEnd);
    node.removeEventListener("click", onClickCapture, true);
    node.removeEventListener("dragstart", preventNativeDrag);
    window.removeEventListener("resize", onResize);
    desktopQuery.removeEventListener("change", onResize);
    deactivate();
  };
}

export const AttachExtensionTagPhysics = Mount.make(
  "AttachExtensionTagPhysics",
  {},
  (node: HTMLAnchorElement) =>
    Effect.acquireRelease(
      Effect.sync(() => attachExtensionTagPhysics(node)),
      (detach) => Effect.sync(detach),
    ).pipe(Effect.as(Component.noop)),
);
