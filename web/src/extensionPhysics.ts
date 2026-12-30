/**
 * Small 2D rigid-body simulation for the hanging Chrome Extension tag.
 *
 * The tag is a rectangular rigid body with mass and rotational inertia. It is
 * pulled toward the hanging anchor by a damped elastic cord attached at the
 * tag's eyelet, pulled by gravity at its center of mass, and collides with the
 * viewport walls using impulse-based collision response (restitution + Coulomb
 * friction). Dragging attaches a damped spring from the grabbed point on the
 * tag to the pointer, so the tag can be flung and bounced around the screen.
 */

export interface Vec2 {
  readonly x: number;
  readonly y: number;
}

export interface ExtensionPhysicsBounds {
  readonly width: number;
  readonly height: number;
}

export interface ExtensionPhysicsBody {
  x: number;
  y: number;
  vx: number;
  vy: number;
  /** Radians, clockwise positive in screen coordinates. */
  angle: number;
  omega: number;
}

export interface ExtensionPhysicsConfig {
  readonly width: number;
  readonly height: number;
  readonly anchor: Vec2;
  readonly bounds: ExtensionPhysicsBounds;
  readonly initial: {
    readonly x: number;
    readonly y: number;
    readonly angle?: number;
  };
  /** Distance from the top edge of the tag to the cord eyelet. */
  readonly eyeletInset?: number;
  readonly gravity?: number;
  /** Spring stiffness per unit mass (1 / s^2). */
  readonly springStiffness?: number;
  readonly springDamping?: number;
  /** If omitted, derived so the initial pose is the static equilibrium. */
  readonly restLength?: number;
  readonly linearDamping?: number;
  readonly angularDamping?: number;
  readonly restitution?: number;
  readonly friction?: number;
  readonly wallMargin?: number;
  readonly dragStiffness?: number;
  readonly dragDamping?: number;
  readonly maxDragForce?: number;
  readonly maxSpeed?: number;
  readonly maxAngularSpeed?: number;
  readonly maxSubstep?: number;
}

export interface CordSegment {
  readonly eyeletX: number;
  readonly eyeletY: number;
  readonly anchorX: number;
  readonly anchorY: number;
  readonly length: number;
}

const DEFAULT_EYELET_INSET = 12;
const DEFAULT_GRAVITY = 1600;
const DEFAULT_SPRING_STIFFNESS = 64;
const DEFAULT_SPRING_DAMPING = 2.0;
const DEFAULT_LINEAR_DAMPING = 0.45;
const DEFAULT_ANGULAR_DAMPING = 2.0;
const DEFAULT_RESTITUTION = 0.72;
const DEFAULT_FRICTION = 0.08;
const DEFAULT_DRAG_STIFFNESS = 1100;
const DEFAULT_DRAG_DAMPING = 66;
const DEFAULT_MAX_DRAG_FORCE = 120000;
const DEFAULT_MAX_SPEED = 3200;
const DEFAULT_MAX_ANGULAR_SPEED = 24;
const DEFAULT_MAX_SUBSTEP = 0.006;
const RESTITUTION_SPEED_THRESHOLD = 36;

const clamp = (value: number, min: number, max: number): number =>
  Math.min(max, Math.max(min, value));

interface GrabState {
  readonly localX: number;
  readonly localY: number;
  pointerX: number;
  pointerY: number;
}

interface Contact {
  readonly penetration: number;
  readonly nx: number;
  readonly ny: number;
  readonly cx: number;
  readonly cy: number;
}

export class ExtensionPhysics {
  readonly width: number;
  readonly height: number;
  readonly halfWidth: number;
  readonly halfHeight: number;
  readonly eyeletLocalY: number;
  readonly inertia: number;
  readonly gravity: number;
  readonly springStiffness: number;
  readonly springDamping: number;
  readonly restLength: number;
  readonly linearDamping: number;
  readonly angularDamping: number;
  readonly restitution: number;
  readonly friction: number;
  readonly wallMargin: number;
  readonly dragStiffness: number;
  readonly dragDamping: number;
  readonly maxDragForce: number;
  readonly maxSpeed: number;
  readonly maxAngularSpeed: number;
  readonly maxSubstep: number;

  anchorX: number;
  anchorY: number;
  boundsWidth: number;
  boundsHeight: number;
  readonly body: ExtensionPhysicsBody;

  private grab: GrabState | null = null;

  constructor(config: ExtensionPhysicsConfig) {
    this.width = Math.max(1, config.width);
    this.height = Math.max(1, config.height);
    this.halfWidth = this.width / 2;
    this.halfHeight = this.height / 2;
    const eyeletInset = config.eyeletInset ?? DEFAULT_EYELET_INSET;
    this.eyeletLocalY = clamp(eyeletInset, 0, this.height) - this.halfHeight;
    this.inertia = (this.width * this.width + this.height * this.height) / 12;

    this.gravity = config.gravity ?? DEFAULT_GRAVITY;
    this.springStiffness = config.springStiffness ?? DEFAULT_SPRING_STIFFNESS;
    this.springDamping = config.springDamping ?? DEFAULT_SPRING_DAMPING;
    this.linearDamping = config.linearDamping ?? DEFAULT_LINEAR_DAMPING;
    this.angularDamping = config.angularDamping ?? DEFAULT_ANGULAR_DAMPING;
    this.restitution = config.restitution ?? DEFAULT_RESTITUTION;
    this.friction = config.friction ?? DEFAULT_FRICTION;
    this.wallMargin = config.wallMargin ?? 0;
    this.dragStiffness = config.dragStiffness ?? DEFAULT_DRAG_STIFFNESS;
    this.dragDamping = config.dragDamping ?? DEFAULT_DRAG_DAMPING;
    this.maxDragForce = config.maxDragForce ?? DEFAULT_MAX_DRAG_FORCE;
    this.maxSpeed = config.maxSpeed ?? DEFAULT_MAX_SPEED;
    this.maxAngularSpeed = config.maxAngularSpeed ?? DEFAULT_MAX_ANGULAR_SPEED;
    this.maxSubstep = config.maxSubstep ?? DEFAULT_MAX_SUBSTEP;

    this.anchorX = config.anchor.x;
    this.anchorY = config.anchor.y;
    this.boundsWidth = config.bounds.width;
    this.boundsHeight = config.bounds.height;

    this.body = {
      x: config.initial.x,
      y: config.initial.y,
      vx: 0,
      vy: 0,
      angle: config.initial.angle ?? 0,
      omega: 0,
    };

    if (config.restLength !== undefined) {
      this.restLength = Math.max(0, config.restLength);
    } else {
      const eyelet = this.getEyeletPosition();
      const distance = Math.hypot(eyelet.x - this.anchorX, eyelet.y - this.anchorY);
      const equilibriumStretch = this.gravity / this.springStiffness;
      this.restLength = Math.max(0, distance - equilibriumStretch);
    }
  }

  get isDragging(): boolean {
    return this.grab !== null;
  }

  getState(): ExtensionPhysicsBody {
    return { ...this.body };
  }

  getEyeletPosition(): Vec2 {
    const { x, y, angle } = this.body;
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    return {
      x: x - sin * this.eyeletLocalY,
      y: y + cos * this.eyeletLocalY,
    };
  }

  getCordSegment(): CordSegment {
    const eyelet = this.getEyeletPosition();
    return {
      eyeletX: eyelet.x,
      eyeletY: eyelet.y,
      anchorX: this.anchorX,
      anchorY: this.anchorY,
      length: Math.hypot(eyelet.x - this.anchorX, eyelet.y - this.anchorY),
    };
  }

  getCorners(): ReadonlyArray<Vec2> {
    const { x, y, angle } = this.body;
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const hw = this.halfWidth;
    const hh = this.halfHeight;
    return [
      { x: x + cos * hw - sin * -hh, y: y + sin * hw + cos * -hh },
      { x: x + cos * hw - sin * hh, y: y + sin * hw + cos * hh },
      { x: x + cos * -hw - sin * hh, y: y + sin * -hw + cos * hh },
      { x: x + cos * -hw - sin * -hh, y: y + sin * -hw + cos * -hh },
    ];
  }

  setAnchor(x: number, y: number): void {
    this.anchorX = x;
    this.anchorY = y;
  }

  setBounds(width: number, height: number): void {
    this.boundsWidth = Math.max(1, width);
    this.boundsHeight = Math.max(1, height);
    const b = this.body;
    b.x = clamp(b.x, 0, this.boundsWidth);
    b.y = clamp(b.y, 0, this.boundsHeight);
    this.resolveCollisions();
  }

  /** Kick the tag with an initial velocity, e.g. to show off the physics. */
  nudge(vx: number, vy: number, omega: number): void {
    const b = this.body;
    b.vx = vx;
    b.vy = vy;
    b.omega = omega;
  }

  beginDrag(pointerX: number, pointerY: number): void {
    const { x, y, angle } = this.body;
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const dx = pointerX - x;
    const dy = pointerY - y;
    this.grab = {
      localX: cos * dx + sin * dy,
      localY: -sin * dx + cos * dy,
      pointerX,
      pointerY,
    };
  }

  moveDrag(pointerX: number, pointerY: number): void {
    if (!this.grab) return;
    this.grab.pointerX = pointerX;
    this.grab.pointerY = pointerY;
  }

  endDrag(): void {
    this.grab = null;
  }

  step(dtSeconds: number): void {
    if (!Number.isFinite(dtSeconds) || dtSeconds <= 0) return;
    const dt = Math.min(dtSeconds, 0.05);
    const substeps = Math.min(
      16,
      Math.max(1, Math.ceil(dt / this.maxSubstep)),
    );
    const h = dt / substeps;
    for (let i = 0; i < substeps; i++) {
      this.integrate(h);
    }
  }

  private integrate(h: number): void {
    const b = this.body;
    const cos = Math.cos(b.angle);
    const sin = Math.sin(b.angle);

    // Eyelet offset from the center of mass in world space.
    const erx = -sin * this.eyeletLocalY;
    const ery = cos * this.eyeletLocalY;

    let fx = 0;
    let fy = this.gravity;
    let torque = 0;

    // Damped elastic cord from the eyelet to the anchor.
    const dx = b.x + erx - this.anchorX;
    const dy = b.y + ery - this.anchorY;
    const distance = Math.hypot(dx, dy);
    if (distance > this.restLength && distance > 1e-6) {
      const nx = dx / distance;
      const ny = dy / distance;
      const eyeletVx = b.vx - b.omega * ery;
      const eyeletVy = b.vy + b.omega * erx;
      const radialVelocity = eyeletVx * nx + eyeletVy * ny;
      const tension = Math.max(
        0,
        this.springStiffness * (distance - this.restLength) +
          this.springDamping * radialVelocity,
      );
      const sx = -nx * tension;
      const sy = -ny * tension;
      fx += sx;
      fy += sy;
      torque += erx * sy - ery * sx;
    }

    // Drag spring connecting the grabbed point to the pointer.
    if (this.grab) {
      const g = this.grab;
      const grx = cos * g.localX - sin * g.localY;
      const gry = sin * g.localX + cos * g.localY;
      const pointerDx = g.pointerX - (b.x + grx);
      const pointerDy = g.pointerY - (b.y + gry);
      const grabVx = b.vx - b.omega * gry;
      const grabVy = b.vy + b.omega * grx;
      let dfx = this.dragStiffness * pointerDx - this.dragDamping * grabVx;
      let dfy = this.dragStiffness * pointerDy - this.dragDamping * grabVy;
      const dragMagnitude = Math.hypot(dfx, dfy);
      if (dragMagnitude > this.maxDragForce) {
        const scale = this.maxDragForce / dragMagnitude;
        dfx *= scale;
        dfy *= scale;
      }
      fx += dfx;
      fy += dfy;
      torque += grx * dfy - gry * dfx;
    }

    // Air resistance. Angular damping is scaled by inertia so it is a decay
    // rate in 1/s rather than a raw torque coefficient.
    fx -= this.linearDamping * b.vx;
    fy -= this.linearDamping * b.vy;
    torque -= this.angularDamping * this.inertia * b.omega;

    // Semi-implicit Euler integration.
    b.vx += fx * h;
    b.vy += fy * h;
    b.omega += (torque / this.inertia) * h;

    const speed = Math.hypot(b.vx, b.vy);
    if (speed > this.maxSpeed) {
      const scale = this.maxSpeed / speed;
      b.vx *= scale;
      b.vy *= scale;
    }
    b.omega = clamp(b.omega, -this.maxAngularSpeed, this.maxAngularSpeed);

    b.x += b.vx * h;
    b.y += b.vy * h;
    b.angle += b.omega * h;

    this.resolveCollisions();
  }

  private resolveCollisions(): void {
    const b = this.body;
    const margin = this.wallMargin;
    const maxX = this.boundsWidth - margin;
    const maxY = this.boundsHeight - margin;

    for (let iteration = 0; iteration < 16; iteration++) {
      const corners = this.getCorners();
      let contact: Contact | null = null;
      for (const corner of corners) {
        if (corner.x > maxX) {
          const penetration = corner.x - maxX;
          if (!contact || penetration > contact.penetration) {
            contact = { penetration, nx: -1, ny: 0, cx: corner.x, cy: corner.y };
          }
        }
        if (corner.x < margin) {
          const penetration = margin - corner.x;
          if (!contact || penetration > contact.penetration) {
            contact = { penetration, nx: 1, ny: 0, cx: corner.x, cy: corner.y };
          }
        }
        if (corner.y > maxY) {
          const penetration = corner.y - maxY;
          if (!contact || penetration > contact.penetration) {
            contact = { penetration, nx: 0, ny: -1, cx: corner.x, cy: corner.y };
          }
        }
        if (corner.y < margin) {
          const penetration = margin - corner.y;
          if (!contact || penetration > contact.penetration) {
            contact = { penetration, nx: 0, ny: 1, cx: corner.x, cy: corner.y };
          }
        }
      }

      if (!contact) return;
      this.applyContact(contact);
    }
  }

  private applyContact(contact: Contact): void {
    const b = this.body;
    const { nx, ny, cx, cy, penetration } = contact;

    // Positional correction so the deepest corner leaves the wall.
    b.x += nx * penetration;
    b.y += ny * penetration;

    const rx = cx - b.x;
    const ry = cy - b.y;
    const contactVx = b.vx - b.omega * ry;
    const contactVy = b.vy + b.omega * rx;
    const normalVelocity = contactVx * nx + contactVy * ny;
    if (normalVelocity >= 0) return;

    const rn = rx * ny - ry * nx;
    const effectiveNormalMass = 1 + (rn * rn) / this.inertia;
    const restitution =
      -normalVelocity > RESTITUTION_SPEED_THRESHOLD ? this.restitution : 0;
    const j = (-(1 + restitution) * normalVelocity) / effectiveNormalMass;

    b.vx += j * nx;
    b.vy += j * ny;
    b.omega += (rn * j) / this.inertia;

    // Coulomb friction along the wall tangent.
    const tx = -ny;
    const ty = nx;
    const tangentVelocity = contactVx * tx + contactVy * ty;
    const rt = rx * ty - ry * tx;
    const effectiveTangentMass = 1 + (rt * rt) / this.inertia;
    let jt = -tangentVelocity / effectiveTangentMass;
    const maxFriction = this.friction * Math.abs(j);
    jt = clamp(jt, -maxFriction, maxFriction);

    b.vx += jt * tx;
    b.vy += jt * ty;
    b.omega += (rt * jt) / this.inertia;
  }
}
