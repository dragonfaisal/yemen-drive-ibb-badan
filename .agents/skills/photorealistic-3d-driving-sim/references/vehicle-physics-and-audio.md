# AAA Vehicle Physics, Solid Collisions, Cockpit & Multi-RPM Audio

## 1. True 3D Vehicle Physics (Single RigidBody3D + 4-Wheel Casts + Pacejka)

Production realistic driving games (Forza, ETS2, BeamNG-style mobile sims, CarX)
avoid multi-joint physics cars (which explode or jitter) and instead model **one
`RigidBody3D` chassis** supported by **4 independent wheel `ShapeCast3D` (or
multi-ray) suspensions** running on **Jolt Physics**:

### A. Suspension Spring-Damper + Anti-Roll Bar
For each wheel $i \in \{FL, FR, RL, RR\}$:
1. Cast downward along `-chassis_up` from wheel hub mount by `rest_length + wheel_radius`.
2. Compression $x_i = \text{clamp}(L_0 - d_i, 0, L_{\max})$.
3. Compression velocity $v_i = (x_i - x_{i,\text{prev}}) / \Delta t$.
4. Spring-damper normal force:
   $$F_{n,i} = \max\left(0,\; k_{\text{spring}} \cdot x_i + c_{\text{damp}} \cdot v_i\right)$$
5. **Anti-Roll Bar (Prevents Boat-Like Tipping):**
   $$F_{\text{arb}} = k_{\text{arb}} \cdot (x_{\text{left}} - x_{\text{right}})$$
   Add $+F_{\text{arb}}$ to left wheel normal force and $-F_{\text{arb}}$ to right wheel (separately for front and rear axles).
6. Apply $F_{n,i} \cdot \hat{n}_{\text{ground}}$ at the wheel's world contact point (`apply_force(force, contact_point - global_position)`).
7. Drive visual wheel vertical offset directly from real-time wheel contact distance!

### B. Pacejka Magic Formula Tire Forces + Friction Circle
For each grounded wheel with vertical load $F_z = F_{n,i}$ and surface grip multiplier $\mu_{\text{surf}}$ (asphalt `1.05`, wet asphalt `0.72`, mountain dirt `0.68`, loose sand `0.58`):
- **Slip Angle** (lateral): $\alpha = \operatorname{atan2}(v_{\text{lat}}, |v_{\text{long}}| + 0.5)$
- **Slip Ratio** (longitudinal): $\kappa = \frac{\omega R - v_{\text{long}}}{\max(|v_{\text{long}}|, 1.0)}$
- **Simplified Pacejka Curve:**
  $$f(s) = D \cdot \sin\big(C \cdot \arctan(B \cdot s - E \cdot (B \cdot s - \arctan(B \cdot s)))\big)$$
  - Typical SUV/Off-road lateral params: $B = 8.5,\; C = 1.35,\; D = \mu_{\text{surf}} \cdot F_z,\; E = -0.5$.
  - Typical longitudinal params: $B = 10.0,\; C = 1.65,\; D = \mu_{\text{surf}} \cdot F_z,\; E = 0.2$.
- **Friction Circle Clamp:** Ensure $\sqrt{F_{\text{long}}^2 + F_{\text{lat}}^2} \le \mu_{\text{surf}} \cdot F_z$ so heavy braking naturally reduces cornering grip (and triggers ABS/understeer realistically).

### C. Drivetrain, Slope Gravity & Anti-Cheat Climbing
- **Real Torque Curve:** Sample engine torque from an RPM curve (`850..6200 RPM`), multiply by gear ratio (`D1..D6` or `R`), final drive (`3.9–4.3`), and optional **4L Transfer Case (`2.6x` torque, capped speed)** for steep mountain hairpins.
- **Zero Elevator Cheats:** NEVER clamp net uphill acceleration to a positive floor (`max(1.2, ...)`). Let true Newtonian gravity (`-g * sin(slope)`) stall an under-torqued vehicle smoothly on steep hills and roll it back naturally unless the player downshifts or engages `4L`!
- **Steep Mountain Cliff Blocker (`> 35°`, `normal.y < 0.819`):** Reject non-drivable cliff walls as wheel ground contacts and enforce solid hull collision push-back so vehicles NEVER climb vertical mountains or clip inside slopes.

### D. Impenetrable Multi-Layer Collisions
- Enable **Continuous Collision Detection (`continuous_cd = true`)** on the player `RigidBody3D`.
- Use convex hull collision for the vehicle chassis + solid `StaticBody3D` colliders on buildings (`backface_collision = true`), stone parapets, curbs, and medians.
- For custom kinematic/hybrid controllers, combine **8-ray perimeter hull sweeps** with **exact 2D spatial-hash polygon push-out** on front/rear hull circles so zero ghosting is mathematically possible.

## 2. Cockpit Camera & Mobile Ergonomics Standards
- **Cockpit Framing Rule (`> 80%` Clear View):**
  - Verify vertically via camera FOV trigonometry (`FOV = 70–75°`): steering wheel top rim must stay below `-20°` from eye level (occupying **only bottom `16–20%`** of viewport).
  - Slim A-pillars pushed to outer edges, compact high rearview mirror, visible sculpted hood contour ahead, and **touch free-look** (`±70°` yaw, `±20°` pitch) with smooth auto-recenter when driving.
- **Mobile Multi-Touch Layout Rules:**
  - Track independent `event.index` fingers for Steering, Gas, Brake, Handbrake, Horn, and Free-Look Orbit.
  - Keep `>= 50–60px` visual gap between Left `◀` and Right `▶` buttons and `<= 4px` hitbox expansion (ZERO hitbox overlap!).
  - Support 3 steering modes (`Buttons` with progressive `pow(x, 1.85)` ramp, `Smooth Analog Slider`, `Phone Tilt / Gyro`), `Cruise Control`, `4L` toggle, and toggleable `Haptics`.

## 3. Multi-RPM Realistic Vehicle Audio (Zero Sine-Wave Buzz)
1. **Master Limiter Mandatory:** Add `AudioEffectLimiter` (`ceiling_db = -1.5`, `threshold_db = -6.0`) on Master bus so phone speakers never clip.
2. **Multi-RPM Engine Layers (Bungee / FMOD-style Crossfading):**
   - Bundle 4–5 seamless short CC0 recorded engine loops (`idle`, `low_rpm`, `mid_rpm`, `high_rpm`, `decel_off_throttle`).
   - Drive pitch smoothly from `engine_rpm` and equal-power crossfade gains across adjacent RPM bands + blend on-throttle load vs off-throttle overrun!
3. **Dynamic Surface & Physics Foley:**
   - **Tire Roll:** Crossfade asphalt hum, dirt/gravel crunch, and wet spray based on surface + speed.
   - **Tire Skid:** Volume & pitch driven by `max(abs(slip_angle), abs(slip_ratio))` above threshold.
   - **Suspension & Impact Thud:** Velocity-scaled low-passed thump on landings, potholes, and wall impacts.
   - **Spatial 3D World Audio:** Wind rush scaling with `speed^2`, waterfall/river `AudioStreamPlayer3D`, birds, and traffic doppler.
