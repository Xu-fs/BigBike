const assert = require('node:assert/strict');
const { tracks, createBike, stepBike } = require('../physics.js');

function ride(track, jump, tilt = 0) {
  const b = createBike(track);
  while (!b.done && b.time < 120) {
    const remaining = track.logs[b.log] - b.x;
    if (jump && b.ground && remaining < b.v * .36 && remaining > 2) b.buffer = .16;
    stepBike(b, { gas:true, brake:false, tilt }, 1/120);
    assert.ok(Number.isFinite(b.x + b.y + b.angle + b.v));
  }
  assert.ok(b.done);
  assert.equal(b.x, track.length);
  assert.equal(b.log, track.logs.length);
  return b;
}

for (const track of tracks) {
  const flat = ride(track, false);
  const clear = ride(track, true);
  assert.equal(clear.cleared, track.logs.length);
  assert.equal(clear.crashes, 0);
  assert.ok(clear.time < flat.time);
  assert.ok(ride(track, true, 1).crashes > 0);
  console.log(track.name, flat.time.toFixed(2), clear.time.toFixed(2));
}
const b = createBike(tracks[0]);
for (let i=0;i<120;i++) stepBike(b, {gas:true,tilt:0}, 1/120);
assert.ok(b.v > 0);
for (let i=0;i<240;i++) stepBike(b, {brake:true,tilt:0}, 1/120);
assert.equal(b.v,0);

// Restart from a dead stop on the steepest uphill segment of the third course.
const uphill = createBike(tracks[2]);
uphill.x=586.26;
for (let i=0;i<360;i++) stepBike(uphill, {gas:true,tilt:0}, 1/120);
assert.ok(uphill.x>589);
