import * as THREE from 'three';
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';

const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
renderer.setPixelRatio(window.devicePixelRatio || 1);
document.body.appendChild(renderer.domElement);

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(50, 1, 0.01, 10000);
camera.position.set(0, 0, 3);
scene.add(new THREE.AmbientLight(0xffffff, 1.2));
const sun = new THREE.DirectionalLight(0xffffff, 2);
sun.position.set(2, 4, 3);
scene.add(sun);

const controls = new OrbitControls(camera, renderer.domElement);
controls.enableDamping = true;
controls.screenSpacePanning = true;

function notify(msg) {
  if (window.Viewer && window.Viewer.postMessage) window.Viewer.postMessage(msg);
}

function resize() {
  const w = window.innerWidth, h = window.innerHeight;
  renderer.setSize(w, h);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
}
window.addEventListener('resize', resize);
resize();

function frame(root) {
  const box = new THREE.Box3().setFromObject(root);
  if (box.isEmpty()) return;
  const size = box.getSize(new THREE.Vector3());
  const center = box.getCenter(new THREE.Vector3());
  const radius = Math.max(size.x, size.y, size.z, 1e-3) * 0.5;
  const dist = radius / Math.tan((camera.fov * Math.PI) / 360) * 1.4;
  camera.near = dist / 1000;
  camera.far = dist * 1000;
  camera.updateProjectionMatrix();
  controls.target.copy(center);
  camera.position.copy(center).add(new THREE.Vector3(0, radius * 0.3, dist));
  controls.update();
}

window.loadGlb = function (base64) {
  try {
    const bin = atob(base64);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    new GLTFLoader().parse(bytes.buffer, '', (gltf) => {
      gltf.scene.traverse((o) => {
        if (o.isPoints) {
          o.material.size = 3;
          o.material.sizeAttenuation = false;
        }
      });
      scene.add(gltf.scene);
      frame(gltf.scene);
      notify('loaded');
    }, (err) => notify('error:' + (err && err.message ? err.message : err)));
  } catch (e) {
    notify('error:' + e.message);
  }
};

renderer.setAnimationLoop(() => {
  controls.update();
  renderer.render(scene, camera);
});
notify('ready');