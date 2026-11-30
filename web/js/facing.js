// PURE LOGIC: which way she faces, from the phone's orientation event, flat or held upright.
// The plain compass reading points along the phone's top edge: right while the phone lies flat, but held up in
// front of her face the top edge points at the sky. So, held up, Beacon uses where the BACK of the phone points
// (the W3C "compass heading" formula). On an iPhone the event's alpha has no fixed north, so its offset to the
// compass is learned while the phone lies flat.

const RAD = Math.PI / 180;

// Where the back of the phone points, in degrees from north, given an alpha that is measured from north.
export function backHeading(alpha, beta, gamma) {
  const x = beta * RAD, y = gamma * RAD, z = alpha * RAD;
  const vx = -Math.cos(z) * Math.sin(y) - Math.sin(z) * Math.sin(x) * Math.cos(y);
  const vy = -Math.sin(z) * Math.sin(y) + Math.cos(z) * Math.sin(x) * Math.cos(y);
  if (Math.hypot(vx, vy) < 0.2) return null; // pointing almost straight up or down
  const h = Math.atan2(vx, vy) / RAD;
  return (h + 360) % 360;
}

const upright = (beta, gamma) => Math.abs(beta) > 45 || Math.abs(gamma) > 45;

// state: { offset } kept between events. Returns degrees, or null when it can't tell.
export function facingFrom(e, state) {
  const { alpha, beta, gamma } = e;
  const compass = e.webkitCompassHeading;
  if (compass != null && compass >= 0) {
    if (alpha != null && !upright(beta || 0, gamma || 0)) state.offset = (360 - compass - alpha + 720) % 360;
    if (alpha != null && beta != null && gamma != null && upright(beta, gamma) && state.offset != null) {
      return backHeading((alpha + state.offset) % 360, beta, gamma) ?? compass;
    }
    return compass;
  }
  if (!e.absolute || alpha == null) return null;
  if (beta != null && gamma != null && upright(beta, gamma)) return backHeading(alpha, beta, gamma) ?? (360 - alpha) % 360;
  return (360 - alpha) % 360;
}
