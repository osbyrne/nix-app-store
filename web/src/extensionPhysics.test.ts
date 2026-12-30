import { describe, expect, it } from "bun:test";
import { ExtensionPhysics } from "./extensionPhysics";

const TAG_WIDTH = 194;
const TAG_HEIGHT = 139;
const VIEWPORT_WIDTH = 1440;
const VIEWPORT_HEIGHT = 900;
const HANGING_TOP = 16;

function hangingRightTag(overrides: Partial<ConstructorParameters<typeof ExtensionPhysics>[0]> = {}) {
  const rightGap = 32;
  const anchorX = VIEWPORT_WIDTH - rightGap - TAG_WIDTH / 2;
  return new ExtensionPhysics({
    width: TAG_WIDTH,
    height: TAG_HEIGHT,
    anchor: { x: anchorX, y: 0 },
    bounds: { width: VIEWPORT_WIDTH, height: VIEWPORT_HEIGHT },
    initial: { x: anchorX, y: HANGING_TOP + TAG_HEIGHT / 2 },
    ...overrides,
  });
}

function cornersInside(physics: ExtensionPhysics, width: number, height: number): boolean {
  return physics
    .getCorners()
    .every(
      (corner) =>
        corner.x >= -0.5 &&
        corner.x <= width + 0.5 &&
        corner.y >= -0.5 &&
        corner.y <= height + 0.5,
    );
}

describe("ExtensionPhysics", () => {
  it("hangs in static equilibrium at the initial pose", () => {
    const physics = hangingRightTag();
    const initial = physics.getState();
    for (let i = 0; i < 240; i++) {
      physics.step(1 / 60);
    }
    const settled = physics.getState();
    expect(Math.abs(settled.x - initial.x)).toBeLessThan(0.5);
    expect(Math.abs(settled.y - initial.y)).toBeLessThan(0.5);
    expect(Math.abs(settled.angle)).toBeLessThan(0.005);
    expect(Math.hypot(settled.vx, settled.vy)).toBeLessThan(5);
  });

  it("bounces off the right wall and stays inside the viewport", () => {
    const physics = hangingRightTag();
    physics.nudge(320, 40, 1.1);

    let hitWall = false;
    let bouncedBack = false;
    let minVxAfterHit = Infinity;
    for (let i = 0; i < 240; i++) {
      physics.step(1 / 60);
      const state = physics.getState();
      expect(cornersInside(physics, VIEWPORT_WIDTH, VIEWPORT_HEIGHT)).toBe(true);
      const rightmost = Math.max(...physics.getCorners().map((corner) => corner.x));
      if (rightmost > VIEWPORT_WIDTH - 1) {
        hitWall = true;
      }
      if (hitWall) {
        minVxAfterHit = Math.min(minVxAfterHit, state.vx);
        if (state.vx < -80) {
          bouncedBack = true;
        }
      }
    }
    expect(hitWall).toBe(true);
    expect(bouncedBack).toBe(true);
    expect(minVxAfterHit).toBeLessThan(0);
  });

  it("bounces off the left wall too", () => {
    const anchorX = TAG_WIDTH / 2 + 24;
    const physics = new ExtensionPhysics({
      width: TAG_WIDTH,
      height: TAG_HEIGHT,
      anchor: { x: anchorX, y: 0 },
      bounds: { width: VIEWPORT_WIDTH, height: VIEWPORT_HEIGHT },
      initial: { x: anchorX, y: HANGING_TOP + TAG_HEIGHT / 2 },
    });
    physics.nudge(-320, 30, -1);

    let hitWall = false;
    let bouncedBack = false;
    for (let i = 0; i < 240; i++) {
      physics.step(1 / 60);
      const leftmost = Math.min(...physics.getCorners().map((corner) => corner.x));
      if (leftmost < 1) {
        hitWall = true;
      }
      if (hitWall && physics.getState().vx > 80) {
        bouncedBack = true;
      }
      expect(cornersInside(physics, VIEWPORT_WIDTH, VIEWPORT_HEIGHT)).toBe(true);
    }
    expect(hitWall).toBe(true);
    expect(bouncedBack).toBe(true);
  });

  it("drags toward the pointer and springs back to hang after release", () => {
    const physics = hangingRightTag();
    const start = physics.getState();
    physics.beginDrag(start.x, start.y);

    const targetX = 360;
    const targetY = 430;
    const dragDuration = 0.9;
    const steps = Math.round(dragDuration * 60);
    for (let i = 1; i <= steps; i++) {
      const t = i / steps;
      const eased = t * t * (3 - 2 * t);
      physics.moveDrag(
        start.x + (targetX - start.x) * eased,
        start.y + (targetY - start.y) * eased,
      );
      physics.step(1 / 60);
      expect(cornersInside(physics, VIEWPORT_WIDTH, VIEWPORT_HEIGHT)).toBe(true);
    }

    const dragged = physics.getState();
    expect(Math.hypot(dragged.x - targetX, dragged.y - targetY)).toBeLessThan(110);
    // Pulled sideways by the cord, the rigid tag tilts toward the anchor.
    expect(Math.abs(dragged.angle)).toBeGreaterThan(0.2);

    physics.endDrag();
    for (let i = 0; i < 60 * 9; i++) {
      physics.step(1 / 60);
      expect(cornersInside(physics, VIEWPORT_WIDTH, VIEWPORT_HEIGHT)).toBe(true);
    }

    const settled = physics.getState();
    expect(Math.abs(settled.x - start.x)).toBeLessThan(8);
    expect(Math.abs(settled.y - start.y)).toBeLessThan(8);
    expect(Math.abs(settled.angle)).toBeLessThan(0.08);
  });

  it("stays finite and inside the viewport through violent drags and flings", () => {
    const physics = hangingRightTag();
    const start = physics.getState();
    physics.beginDrag(start.x, start.y);

    const waypoints = [
      { x: 40, y: 40 },
      { x: -400, y: 2000 },
      { x: 1500, y: -300 },
      { x: 120, y: 820 },
      { x: 900, y: 300 },
    ];

    let currentX = start.x;
    let currentY = start.y;
    for (let segment = 0; segment < waypoints.length; segment++) {
      const target = waypoints[segment]!;
      const fromX = currentX;
      const fromY = currentY;
      for (let i = 1; i <= 12; i++) {
        const t = i / 12;
        currentX = fromX + (target.x - fromX) * t;
        currentY = fromY + (target.y - fromY) * t;
        physics.moveDrag(currentX, currentY);
        physics.step(1 / 60);
        const state = physics.getState();
        expect(Number.isFinite(state.x + state.y + state.vx + state.vy + state.angle + state.omega)).toBe(true);
        expect(cornersInside(physics, VIEWPORT_WIDTH, VIEWPORT_HEIGHT)).toBe(true);
      }
    }

    physics.endDrag();
    for (let i = 0; i < 60 * 10; i++) {
      physics.step(1 / 60);
      const state = physics.getState();
      expect(Number.isFinite(state.x + state.y + state.vx + state.vy + state.angle + state.omega)).toBe(true);
      expect(cornersInside(physics, VIEWPORT_WIDTH, VIEWPORT_HEIGHT)).toBe(true);
    }
  });

  it("keeps the body inside the viewport when bounds shrink", () => {
    const physics = hangingRightTag();
    physics.setBounds(700, 500);
    expect(cornersInside(physics, 700, 500)).toBe(true);
  });
});
