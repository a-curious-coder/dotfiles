// Drawing sheet helpers (part-drawing skill). Load three.js r128 and the part's .js data file first.
// const D = drawing("view_trigger");            // name in window.PARTS, or a list of { name, color } for an assembly
// const F = D.view("v-front", [0,-1,0], [0,0,1]); // element id, direction the camera sits in, screen-up axis
// D.dim(F, F.P(x,y,z), F.P(x,y,z), "below", 30, "37");  D.leader(F, F.P(...), dx, dy, "R13");
(function () {
  const NS = "http://www.w3.org/2000/svg";
  function add(svg, tag, attrs, text) {
    const e = document.createElementNS(NS, tag);
    for (const k in attrs) e.setAttribute(k, attrs[k]);
    if (text) e.textContent = text;
    svg.appendChild(e);
    return e;
  }

  // name: one part name, or for an assembly a list of { name, color } (color as 0xRRGGBB; default light blue-grey).
  window.drawing = function (name, { scale = 4 } = {}) {
    const list = Array.isArray(name) ? name : [{ name }];
    const bb = new THREE.Box3();
    let vol = 0;   // closed meshes: sum of signed tetrahedra, mm³
    const items = list.map(({ name: n, color = 0xc8d0dc }) => {
      const arr = window.PARTS && window.PARTS[n];
      if (!arr) throw new Error("part data not loaded: " + n);
      const geo = new THREE.BufferGeometry();
      geo.setAttribute("position", new THREE.Float32BufferAttribute(arr, 3));
      geo.computeVertexNormals();
      geo.computeBoundingBox();
      bb.union(geo.boundingBox);
      for (let i = 0; i < arr.length; i += 9) {
        const [ax, ay, az, bx, by, bz, cx, cy, cz] = arr.slice(i, i + 9);
        vol += (ax * (by * cz - bz * cy) - ay * (bx * cz - bz * cx) + az * (bx * cy - by * cx)) / 6;
      }
      return { geo, color, edges: new THREE.EdgesGeometry(geo, 25) };
    });
    const C = bb.getCenter(new THREE.Vector3());

    // Every orthographic view shares the scale and the bounding-box centre, so views line up in third-angle layout.
    function view(id, dir, up, { scale: s = scale, clip = null } = {}) {
      const el = document.getElementById(id), W = el.clientWidth, H = el.clientHeight;
      const r = new THREE.WebGLRenderer({ antialias: true, alpha: true });
      r.setPixelRatio(Math.min(devicePixelRatio, 2)); r.setSize(W, H); r.localClippingEnabled = true;
      el.prepend(r.domElement);
      const scene = new THREE.Scene(), planes = clip ? [clip] : [];
      for (const { geo, color, edges } of items) {
        scene.add(new THREE.Mesh(geo, new THREE.MeshStandardMaterial({ color, roughness: 0.7, metalness: 0.05, clippingPlanes: planes })));
        scene.add(new THREE.LineSegments(edges, new THREE.LineBasicMaterial({ color: 0x3a4148, clippingPlanes: planes })));
        if (clip) {   // back faces seen through the cut stand in for the cut face; draw them hatched
          const m = new THREE.MeshBasicMaterial({ color: 0xe9ecf0, side: THREE.BackSide, clippingPlanes: planes });
          m.onBeforeCompile = (sh) => { sh.fragmentShader = sh.fragmentShader.replace("#include <dithering_fragment>",
            "#include <dithering_fragment>\n if (mod(gl_FragCoord.x - gl_FragCoord.y, 9.0) < 1.6) gl_FragColor.rgb = vec3(0.35, 0.38, 0.42);"); };
          scene.add(new THREE.Mesh(geo, m));
        }
      }
      scene.add(new THREE.HemisphereLight(0xffffff, 0x8090a0, 0.85));
      const sun = new THREE.DirectionalLight(0xffffff, 0.55); sun.position.set(-60, -120, 160); scene.add(sun);
      const cam = new THREE.OrthographicCamera(-W / 2 / s, W / 2 / s, H / 2 / s, -H / 2 / s, -1000, 1000);
      cam.position.copy(C).addScaledVector(new THREE.Vector3(...dir).normalize(), 300);
      cam.up.set(...up); cam.lookAt(C); cam.updateMatrixWorld();
      r.render(scene, cam);
      const svg = document.createElementNS(NS, "svg");
      svg.innerHTML = '<defs><marker id="a' + id + '" viewBox="0 0 10 10" refX="10" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0 1 L10 5 L0 9 Z" fill="#1d2327"/></marker></defs>';
      el.appendChild(svg);
      // P: model point (mm) to pixel position in this view.
      const P = (x, y, z) => { const v = new THREE.Vector3(x, y, z).project(cam); return [(v.x + 1) / 2 * W, (1 - v.y) / 2 * H]; };
      return { svg, P, mk: "url(#a" + id + ")" };
    }

    // Linear dimension between two feature points. side: "below", "above", "left" or "right"; off in px.
    function dim(v, p1, p2, side, off, label) {
      const { svg, mk } = v, horiz = side === "below" || side === "above";
      if (horiz) {
        const y = side === "below" ? Math.max(p1[1], p2[1]) + off : Math.min(p1[1], p2[1]) - off, s = side === "below" ? 1 : -1;
        for (const p of [p1, p2]) add(svg, "line", { class: "dl", x1: p[0], y1: p[1] + 3 * s, x2: p[0], y2: y + 4 * s });
        add(svg, "line", { class: "dl", x1: p1[0], y1: y, x2: p2[0], y2: y, "marker-start": mk, "marker-end": mk });
        add(svg, "text", { x: (p1[0] + p2[0]) / 2, y: y - 4, "text-anchor": "middle" }, label);
      } else {
        const x = side === "left" ? Math.min(p1[0], p2[0]) - off : Math.max(p1[0], p2[0]) + off, s = side === "left" ? -1 : 1;
        for (const p of [p1, p2]) add(svg, "line", { class: "dl", x1: p[0] + 3 * s, y1: p[1], x2: x + 4 * s, y2: p[1] });
        add(svg, "line", { class: "dl", x1: x, y1: p1[1], x2: x, y2: p2[1], "marker-start": mk, "marker-end": mk });
        const ty = (p1[1] + p2[1]) / 2;
        add(svg, "text", { x: x - 5, y: ty, "text-anchor": "middle", transform: `rotate(-90 ${x - 5} ${ty})` }, label);
      }
    }

    // Leader: dot on the feature, line out by (dx, dy) px, short shoulder, label.
    function leader(v, p, dx, dy, label) {
      const e = [p[0] + dx, p[1] + dy], left = dx < 0 || Object.is(dx, -0);
      add(v.svg, "path", { class: "dl", d: `M${p[0]} ${p[1]} L${e[0]} ${e[1]} h${left ? -10 : 10}` });
      add(v.svg, "circle", { cx: p[0], cy: p[1], r: 1.6, fill: "#1d2327" });
      add(v.svg, "text", { x: e[0] + (left ? -13 : 13), y: e[1] + 4, "text-anchor": left ? "end" : "start" }, label);
    }

    // Centre mark: dash-dot cross of half-length r px at pixel point c.
    function centre(v, c, r) {
      add(v.svg, "line", { class: "cl", x1: c[0] - r, y1: c[1], x2: c[0] + r, y2: c[1] });
      add(v.svg, "line", { class: "cl", x1: c[0], y1: c[1] - r, x2: c[0], y2: c[1] + r });
    }

    // Section line between pixel points a and b; arrows point along (ax, ay), the direction the section is seen.
    function sectionLine(v, a, b, letter, [ax, ay] = [0, 1]) {
      add(v.svg, "line", { class: "sec", x1: a[0], y1: a[1], x2: b[0], y2: b[1] });
      for (const p of [a, b]) {
        add(v.svg, "line", { class: "dl", x1: p[0], y1: p[1], x2: p[0] + 14 * ax, y2: p[1] + 14 * ay, "marker-end": v.mk });
        add(v.svg, "text", { x: p[0] - 9 * ax, y: p[1] + (ay > 0 ? -6 : ay < 0 ? 14 : 4), "text-anchor": "middle", "font-weight": "700" }, letter);   // letter on the side away from the arrow
      }
    }

    // Balloon: item number in a circle at (dx, dy) px from the dot on the part, for assembly sheets.
    function balloon(v, p, dx, dy, n) {
      const e = [p[0] + dx, p[1] + dy], r = 10, d = Math.hypot(dx, dy) || 1;
      add(v.svg, "line", { class: "dl", x1: p[0], y1: p[1], x2: e[0] - dx / d * r, y2: e[1] - dy / d * r });
      add(v.svg, "circle", { cx: p[0], cy: p[1], r: 1.6, fill: "#1d2327" });
      add(v.svg, "circle", { cx: e[0], cy: e[1], r, fill: "#fff", stroke: "#1d2327", "stroke-width": 1 });
      add(v.svg, "text", { x: e[0], y: e[1] + 4, "text-anchor": "middle", "font-weight": "700" }, String(n));
    }

    return { bb, C, volume: Math.abs(vol), view, dim, leader, centre, sectionLine, balloon };
  };
})();
