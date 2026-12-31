import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';

interface RoadPoint {
  i: number;
  d: number;
  x: number;
  y: number;
  z: number;
  tx: number;
  tz: number;
  hw: number;
}

interface BuildingCollider {
  id: number;
  poly: [number, number][];
  minx: number;
  maxx: number;
  minz: number;
  maxz: number;
}

interface ChunkManifest {
  chunk_id: string;
  length_m: number;
  geometry_budget: {
    glb_size_kb: number;
    mb_per_km: number;
    static_draw_calls: number;
    total_triangles: number;
    deterministic_glb_sha256: string;
  };
  road_points: RoadPoint[];
  buildings: BuildingCollider[];
}

declare global {
  interface Window {
    __PHASE0_WEB_METRICS__?: Record<string, unknown>;
  }
}

async function boot(): Promise<void> {
  const tBoot = performance.now();
  const appEl = document.getElementById('app')!;
  const speedEl = document.getElementById('speed')!;
  const perfEl = document.getElementById('perf')!;
  const camBtn = document.getElementById('btn-cam')!;
  const resetBtn = document.getElementById('btn-reset')!;

  const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setSize(window.innerWidth, window.innerHeight);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.0;
  appEl.appendChild(renderer.domElement);

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x5a94d0);
  scene.fog = new THREE.FogExp2(0x88b4dc, 0.00028);

  const camera = new THREE.PerspectiveCamera(64, window.innerWidth / window.innerHeight, 0.2, 900);

  const hemi = new THREE.HemisphereLight(0xd8ecff, 0x4a523c, 0.92);
  scene.add(hemi);
  const sun = new THREE.DirectionalLight(0xfff4df, 1.35);
  sun.position.set(120, 180, -80);
  scene.add(sun);

  const loader = new GLTFLoader();
  const tChunk = performance.now();
  const manifestRes = await fetch('./chunks/chunk_000/chunk_000_manifest.json');
  const manifest: ChunkManifest = await manifestRes.json();
  const chunkGltf = await loader.loadAsync('./chunks/chunk_000/chunk_000_scene.glb');
  scene.add(chunkGltf.scene);
  const chunkLoadMs = performance.now() - tChunk;

  // Load Toyota Shas 79 player vehicle
  const carRoot = new THREE.Group();
  const carGltf = await loader.loadAsync('./vehicles/shas_79_hd.glb');
  carGltf.scene.scale.set(2.1, 2.1, 2.5);
  carGltf.scene.position.set(0, 0.359 * 2.1, 0);
  carRoot.add(carGltf.scene);
  scene.add(carRoot);

  const road = manifest.road_points;
  const buildings = manifest.buildings;

  const carState = {
    x: 0,
    y: 0,
    z: 0,
    yaw: 0,
    speed: 0,
    steer: 0,
    camMode: 0, // 0=Chase, 1=Hood
    orbitYaw: 0,
    orbitPitch: 0.22,
  };

  function placeAtRoad(idx: number): void {
    const p = road[Math.max(0, Math.min(road.length - 1, idx))];
    const rx = -p.tz;
    const rz = p.tx;
    carState.x = p.x + rx * 3.4;
    carState.y = p.y + 0.22;
    carState.z = p.z + rz * 3.4;
    carState.yaw = Math.atan2(p.tx, p.tz);
    carState.speed = 0;
    carState.steer = 0;
    carState.orbitYaw = 0;
  }
  placeAtRoad(3);

  function nearestRoadPoint(x: number, z: number): RoadPoint {
    let best = road[0];
    let bestD2 = Infinity;
    for (let i = 0; i < road.length; i++) {
      const dx = x - road[i].x;
      const dz = z - road[i].z;
      const d2 = dx * dx + dz * dz;
      if (d2 < bestD2) {
        bestD2 = d2;
        best = road[i];
      }
    }
    return best;
  }

  function resolveBuildings(x: number, z: number, radius: number): { x: number; z: number; hit: boolean } {
    let ox = x;
    let oz = z;
    let hit = false;
    for (let bi = 0; bi < buildings.length; bi++) {
      const b = buildings[bi];
      if (ox < b.minx - radius || ox > b.maxx + radius || oz < b.minz - radius || oz > b.maxz + radius) continue;
      const poly = b.poly;
      let bestD = Infinity;
      let bestCx = ox;
      let bestCz = oz;
      for (let i = 0; i < poly.length; i++) {
        const [ax, az] = poly[i];
        const [cx, cz] = poly[(i + 1) % poly.length];
        const abx = cx - ax;
        const abz = cz - az;
        const l2 = Math.max(1e-6, abx * abx + abz * abz);
        const t = Math.max(0, Math.min(1, ((ox - ax) * abx + (oz - az) * abz) / l2));
        const px = ax + abx * t;
        const pz = az + abz * t;
        const d = Math.hypot(ox - px, oz - pz);
        if (d < bestD) {
          bestD = d;
          bestCx = px;
          bestCz = pz;
        }
      }
      if (bestD < radius) {
        const dx = ox - bestCx;
        const dz = oz - bestCz;
        const l = Math.max(1e-4, Math.hypot(dx, dz));
        ox = bestCx + (dx / l) * (radius + 0.08);
        oz = bestCz + (dz / l) * (radius + 0.08);
        hit = true;
      }
    }
    return { x: ox, z: oz, hit };
  }

  // Unified multi-touch Pointer Events + keyboard input
  const input = { gas: false, brake: false, left: false, right: false };
  const bindPad = (id: string, key: keyof typeof input) => {
    const el = document.getElementById(id)!;
    let pid: number | null = null;
    el.addEventListener('pointerdown', (e) => {
      e.preventDefault();
      pid = e.pointerId;
      el.setPointerCapture(pid);
      input[key] = true;
      el.style.filter = 'brightness(1.3)';
    });
    const up = (e: PointerEvent) => {
      if (pid === e.pointerId) {
        pid = null;
        input[key] = false;
        el.style.filter = '';
      }
    };
    el.addEventListener('pointerup', up);
    el.addEventListener('pointercancel', up);
  };
  bindPad('pad-gas', 'gas');
  bindPad('pad-brake', 'brake');
  bindPad('pad-left', 'left');
  bindPad('pad-right', 'right');

  // Free orbit camera drag on canvas
  let orbitPid: number | null = null;
  let lastOx = 0;
  let lastOy = 0;
  renderer.domElement.addEventListener('pointerdown', (e) => {
    if (orbitPid === null) {
      orbitPid = e.pointerId;
      lastOx = e.clientX;
      lastOy = e.clientY;
    }
  });
  renderer.domElement.addEventListener('pointermove', (e) => {
    if (orbitPid === e.pointerId) {
      carState.orbitYaw -= (e.clientX - lastOx) * 0.0055;
      carState.orbitPitch = Math.max(0.08, Math.min(0.65, carState.orbitPitch + (e.clientY - lastOy) * 0.004));
      lastOx = e.clientX;
      lastOy = e.clientY;
    }
  });
  const endOrbit = (e: PointerEvent) => {
    if (orbitPid === e.pointerId) orbitPid = null;
  };
  renderer.domElement.addEventListener('pointerup', endOrbit);
  renderer.domElement.addEventListener('pointercancel', endOrbit);

  window.addEventListener('keydown', (e) => {
    if (e.code === 'KeyW' || e.code === 'ArrowUp') input.gas = true;
    if (e.code === 'KeyS' || e.code === 'ArrowDown') input.brake = true;
    if (e.code === 'KeyA' || e.code === 'ArrowLeft') input.left = true;
    if (e.code === 'KeyD' || e.code === 'ArrowRight') input.right = true;
    if (e.code === 'KeyR') placeAtRoad(nearestRoadPoint(carState.x, carState.z).i);
  });
  window.addEventListener('keyup', (e) => {
    if (e.code === 'KeyW' || e.code === 'ArrowUp') input.gas = false;
    if (e.code === 'KeyS' || e.code === 'ArrowDown') input.brake = false;
    if (e.code === 'KeyA' || e.code === 'ArrowLeft') input.left = false;
    if (e.code === 'KeyD' || e.code === 'ArrowRight') input.right = false;
  });

  resetBtn.addEventListener('click', () => placeAtRoad(nearestRoadPoint(carState.x, carState.z).i));
  camBtn.addEventListener('click', () => {
    carState.camMode = (carState.camMode + 1) % 2;
    camBtn.textContent = carState.camMode === 0 ? 'كاميرا: مطاردة' : 'كاميرا: كبوت';
  });

  window.addEventListener('resize', () => {
    camera.aspect = window.innerWidth / window.innerHeight;
    camera.updateProjectionMatrix();
    renderer.setSize(window.innerWidth, window.innerHeight);
  });

  const bootMs = performance.now() - tBoot;
  const frameMsRing: number[] = [];
  let lastT = performance.now();
  let perfTimer = 0;

  function tick(now: number): void {
    requestAnimationFrame(tick);
    const rawMs = now - lastT;
    lastT = now;
    const dt = Math.min(rawMs / 1000, 0.05);
    frameMsRing.push(rawMs);
    if (frameMsRing.length > 120) frameMsRing.shift();

    // Smooth arcade-sim driving physics (x^2 steering + speed sensitivity + solid building collision)
    const steerTarget = (input.left ? 1 : 0) - (input.right ? 1 : 0);
    carState.steer += (steerTarget - carState.steer) * Math.min(1, dt * 6.5);
    const easedSteer = Math.sign(carState.steer) * Math.pow(Math.abs(carState.steer), 1.5);

    if (input.gas) carState.speed += 10.5 * dt;
    else if (input.brake) {
      if (carState.speed > 0.4) carState.speed = Math.max(0, carState.speed - 18.0 * dt);
      else carState.speed = Math.max(-7.0, carState.speed - 6.0 * dt);
    } else {
      carState.speed *= Math.exp(-0.65 * dt);
    }
    carState.speed = Math.max(-7.0, Math.min(28.0, carState.speed));

    const speedFactor = Math.max(0.28, 1.0 - Math.abs(carState.speed) / 36.0);
    if (Math.abs(carState.speed) > 0.15) {
      carState.yaw += easedSteer * 1.45 * speedFactor * Math.sign(carState.speed) * dt;
    }

    const nx = carState.x + Math.sin(carState.yaw) * carState.speed * dt;
    const nz = carState.z + Math.cos(carState.yaw) * carState.speed * dt;
    const col = resolveBuildings(nx, nz, 1.45);
    carState.x = col.x;
    carState.z = col.z;
    if (col.hit) carState.speed *= 0.25;

    const nrp = nearestRoadPoint(carState.x, carState.z);
    carState.y += (nrp.y + 0.22 - carState.y) * Math.min(1, dt * 12.0);

    carRoot.position.set(carState.x, carState.y, carState.z);
    carRoot.rotation.set(0, carState.yaw, 0);

    const lookYaw = carState.yaw + carState.orbitYaw;
    if (carState.camMode === 0) {
      const dist = 8.4;
      const cx = carState.x - Math.sin(lookYaw) * dist * Math.cos(carState.orbitPitch);
      const cz = carState.z - Math.cos(lookYaw) * dist * Math.cos(carState.orbitPitch);
      const cy = carState.y + 1.4 + dist * Math.sin(carState.orbitPitch);
      camera.position.lerp(new THREE.Vector3(cx, cy, cz), Math.min(1, dt * 10));
      camera.lookAt(carState.x, carState.y + 1.35, carState.z);
    } else {
      camera.position.set(
        carState.x + Math.sin(carState.yaw) * 0.85,
        carState.y + 1.65,
        carState.z + Math.cos(carState.yaw) * 0.85,
      );
      camera.lookAt(
        carState.x + Math.sin(carState.yaw) * 35.0,
        carState.y + 1.2,
        carState.z + Math.cos(carState.yaw) * 35.0,
      );
    }

    renderer.render(scene, camera);

    perfTimer += dt;
    if (perfTimer >= 0.25) {
      perfTimer = 0;
      const sorted = [...frameMsRing].sort((a, b) => a - b);
      const p90 = sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * 0.9))] || 16.6;
      const fps = Math.round(1000 / Math.max(1, sorted[Math.floor(sorted.length / 2)] || 16.6));
      const dc = renderer.info.render.calls;
      const tris = renderer.info.render.triangles;
      speedEl.textContent = `${Math.round(Math.abs(carState.speed) * 3.6)} كم/س`;
      perfEl.textContent = `Web 500m | FPS:${fps} | P90:${p90.toFixed(1)}ms | DC:${dc} | Tris:${(tris / 1000).toFixed(1)}k | Chunk:${chunkLoadMs.toFixed(0)}ms`;
      window.__PHASE0_WEB_METRICS__ = {
        phase: 'Phase 0 — 500m Real Slice (Lightweight Web/PWA)',
        engine: 'Three.js + Vite + TypeScript (WebGL2)',
        chunk_id: manifest.chunk_id,
        chunk_glb_sha256: manifest.geometry_budget.deterministic_glb_sha256,
        boot_ms: Math.round(bootMs),
        chunk_load_ms: Math.round(chunkLoadMs * 100) / 100,
        draw_calls: dc,
        rendered_triangles: tris,
        p90_frame_ms_desktop_headless: Math.round(p90 * 10) / 10,
        chunk_glb_kb: manifest.geometry_budget.glb_size_kb,
        mb_per_km: manifest.geometry_budget.mb_per_km,
      };
    }
  }

  requestAnimationFrame(tick);
}

boot().catch((err) => {
  const perfEl = document.getElementById('perf');
  if (perfEl) perfEl.textContent = `ERROR: ${String(err)}`;
  console.error(err);
});
