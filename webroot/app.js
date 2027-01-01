(() => {
  const API = "/data/adb/modules/SAM-A325x_optimizer/webui_api.sh";
  const el = (id) => document.getElementById(id);

  /* Adaptive theme controller */
  const themeToggle = el("themeToggle");
  const themeIcon = el("themeIcon");

  function getPreferredTheme() {
    try {
      return localStorage.getItem("sam_theme") || "system";
    } catch (_) {
      return "system";
    }
  }

  let currentTheme = getPreferredTheme();

  function applyTheme() {
    if (currentTheme === "system") {
      document.documentElement.removeAttribute("data-theme");
    } else {
      document.documentElement.dataset.theme = currentTheme;
    }

    const dark = currentTheme === "dark" ||
      (currentTheme === "system" &&
       window.matchMedia &&
       window.matchMedia("(prefers-color-scheme: dark)").matches);

    if (themeIcon) {
      themeIcon.innerHTML = dark
        ? '<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.93 4.93l1.42 1.42m11.3 11.3 1.42 1.42M2 12h2m16 0h2M4.93 19.07l1.42-1.42m11.3-11.3 1.42-1.42"/>'
        : '<path d="M20.5 15.5A8.5 8.5 0 0 1 8.5 3.5 8.5 8.5 0 1 0 20.5 15.5Z"/>';
    }

    if (themeToggle) {
      themeToggle.title = "Theme: " + currentTheme;
      themeToggle.setAttribute(
        "aria-label",
        "Current theme: " + currentTheme + ". Tap to change."
      );
    }
  }

  applyTheme();

  if (themeToggle) {
    themeToggle.addEventListener("click", () => {
      currentTheme =
        currentTheme === "system" ? "dark" :
        currentTheme === "dark" ? "light" : "system";

      try {
        localStorage.setItem("sam_theme", currentTheme);
      } catch (_) {}

      applyTheme();
    });
  }

  const themeMedia = window.matchMedia
    ? window.matchMedia("(prefers-color-scheme: dark)")
    : null;
  if (themeMedia) {
    themeMedia.addEventListener?.("change", () => {
      if (currentTheme === "system") applyTheme();
    });
  }

  const reducedMotion = window.matchMedia
    ? window.matchMedia("(prefers-reduced-motion: reduce)")
    : null;

  let lastState = null;
  let pollTimer = null;
  let pollInFlight = false;
  let formHydrated = false;
  let toastTimer = null;
  let cbSeq = 0;

  /* Lightweight DOM diff helpers to cut idle layout/style thrashing */
  function setText(node, text) {
    if (!node) return;
    const s = String(text);
    if (node.textContent !== s) node.textContent = s;
  }

  function setClass(node, cls) {
    if (node && node.className !== cls) node.className = cls;
  }

  function setWidth(node, pct) {
    if (!node) return;
    const w = pct.toFixed(1) + "%";
    if (node.style.width !== w) node.style.width = w;
  }

  function shQ(s) {
    return "'" + String(s).replace(/'/g, "'\\''") + "'";
  }

  function showToast(msg, kind = "live") {
    const t = el("toast");
    if (!t) return;
    t.textContent = msg;
    t.className = "toast show " + kind;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { t.className = "toast"; }, 3400);
    if (typeof window.ksu !== "undefined" && typeof window.ksu.toast === "function" && kind === "reboot") {
      try { window.ksu.toast(msg); } catch (_) {}
    }
  }

  // Compatible with callback-name ksu.exec AND Promise wrappers (WebUI X / MMRL)
  function ksuExec(cmd) {
    if (typeof window.ksu !== "undefined" && typeof window.ksu.exec === "function") {
      return new Promise((resolve) => {
        const cb = "_sam_cb_" + Date.now() + "_" + (++cbSeq);
        let settled = false;
        const done = (errno, stdout, stderr) => {
          if (settled) return;
          settled = true;
          clearTimeout(timer);
          delete window[cb];
          resolve({
            errno: Number(errno) || 0,
            stdout: String(stdout || ""),
            stderr: String(stderr || "")
          });
        };
        const timer = setTimeout(() => done(1, "", "Command timed out."), 15000);
        window[cb] = done;
        try {
          const ret = window.ksu.exec(cmd, "{}", cb);
          if (ret && typeof ret.then === "function") {
            ret
              .then((r) => done(r && r.errno !== undefined ? r.errno : 0, r && r.stdout, r && r.stderr))
              .catch((e) => done(1, "", String(e || "exec error")));
          }
        } catch (err) {
          done(1, "", String(err));
        }
      });
    }
    return mockExec(cmd);
  }

  function mockExec(cmd) {
    if (cmd.includes(" status")) {
      return Promise.resolve({
        errno: 0,
        stdout: JSON.stringify({
          ok: true, version: "v1.0.0", versionCode: 100,
          model: "SM-A325F (preview)", device: "a32", kernel: "4.14.357",
          bootApplied: true, profile: "daily", reapplyOnBoot: true,
          needsReboot: false, rebootReasons: "",
          mem: { totalKb: 5784076, availKb: 2450000, swapTotalKb: 3145728, swapUsedKb: 420000, dirtyKb: 1024, cmaTotalKb: 589824 },
          zram: { present: true, active: true, diskBytes: 3221225472, algo: "lz4", availAlgos: ["lzo", "lz4"], streams: 4 },
          vm: { swappiness: 80, vfsCachePressure: 60, dirtyBytes: 67108864, dirtyBgBytes: 16777216, dirtyExpire: 1500, dirtyWriteback: 500, minFreeKb: 12288, extraFreeKb: 24576, watermarkScale: 15, compactUnevictable: 0, oomDumpTasks: 0, statInterval: 15, pageCluster: 0 },
          lmk: { psiSupported: true, profile: "daily", partialMs: "70", completeMs: "700", swapLowPct: "20", thrashing: "100" },
          net: { cc: "bbr", availCc: ["cubic", "reno", "bbr"], qdisc: "fq" },
          io: { scheduler: "mq-deadline", availSched: ["mq-deadline", "bfq", "none"], readAheadKb: 128, nrRequests: 64 },
          cpu: { littleMhz: 1350, bigMhz: 1600, littleGov: "schedutil", bigGov: "schedutil" },
          gpu: { backend: "mtk_gpufreq", enabled: false, curKhz: 450000, minKhz: 380000, maxKhz: 950000, cfgMinKhz: 380000, cfgMaxKhz: 950000, availKhz: [380000, 450000, 550000, 650000, 750000, 850000, 950000] }
        })
      });
    }
    if (cmd.includes(" verify")) return Promise.resolve({ errno: 0, stdout: "Preview mode — open inside KernelSU/APatch/WebUI X to inspect live nodes." });
    if (cmd.includes(" local_changelog")) return Promise.resolve({ errno: 0, stdout: "## v1.0.0\n- Preview mode changelog." });
    if (cmd.includes(" check_update")) return Promise.resolve({ errno: 0, stdout: JSON.stringify({ ok: false, message: "Preview mode (offline)." }) });
    if (cmd.includes(" set_lmk")) return Promise.resolve({ errno: 0, stdout: JSON.stringify({ ok: true, needsReboot: true, message: "Saved (preview) — reboot required for LMKD." }) });
    return Promise.resolve({ errno: 0, stdout: JSON.stringify({ ok: true, needsReboot: false, message: "Applied live (preview, no reboot needed)." }) });
  }

  async function apiCall(...args) {
    const cmd = "sh " + shQ(API) + " " + args.map(shQ).join(" ");
    return ksuExec(cmd);
  }

  async function apiJson(...args) {
    const res = await apiCall(...args);
    try {
      return JSON.parse(res.stdout.trim());
    } catch (_) {
      return {
        ok: false,
        needsReboot: false,
        message: res.stderr.trim() || res.stdout.trim() || "Invalid response"
      };
    }
  }

  async function withBtnLock(btn, fn) {
    if (!btn || btn.disabled) return;
    const orig = btn.innerHTML;
    btn.disabled = true;
    btn.innerHTML = '<span class="spinner"></span>Working…';
    try {
      await fn();
    } finally {
      btn.innerHTML = orig;
      btn.disabled = false;
    }
  }

  function fillSelect(sel, values, labelsFn, selectedVal) {
    if (!sel) return;
    const frag = document.createDocumentFragment();
    values.forEach((v) => {
      const opt = document.createElement("option");
      opt.value = String(v);
      opt.textContent = labelsFn ? labelsFn(v) : String(v);
      if (String(v) === String(selectedVal)) opt.selected = true;
      frag.appendChild(opt);
    });
    sel.textContent = "";
    sel.appendChild(frag);
  }

  function fmtGiB(kb) {
    return (kb / 1048576).toFixed(2) + " GiB";
  }

  function renderStatus(s) {
    if (!s || !s.ok) {
      setClass(el("statusDot"), "dot err");
      setText(el("statusText"), "API error");
      return;
    }
    lastState = s;

    setClass(el("statusDot"), "dot " + (s.bootApplied ? "ok" : ""));
    setText(el("statusText"), s.bootApplied ? "Active" : "Reboot pending");
    setText(el("profileBadge"), String(s.profile || "daily").toUpperCase());

    setText(el("bootBadge"), s.bootApplied ? "boot OK" : "not booted");
    setClass(el("bootBadge"), "pill " + (s.bootApplied ? "pill-ok" : "pill-reboot"));

    el("rebootBanner").classList.toggle("hidden", !s.needsReboot);
    if (s.needsReboot) {
      setText(el("rebootReasonText"), s.rebootReasons || "Some changes apply after reboot.");
    }

    ["battery", "daily", "gaming"].forEach((p) => {
      el("prof-" + p).classList.toggle("selected", s.profile === p);
    });

    // Meters
    const usedKb = Math.max(0, s.mem.totalKb - s.mem.availKb);
    const ramPct = s.mem.totalKb > 0 ? Math.min(100, (usedKb / s.mem.totalKb) * 100) : 0;
    setWidth(el("ramBar"), ramPct);
    setText(el("ramText"), fmtGiB(usedKb) + " / " + fmtGiB(s.mem.totalKb));

    const swapPct = s.mem.swapTotalKb > 0 ? Math.min(100, (s.mem.swapUsedKb / s.mem.swapTotalKb) * 100) : 0;
    setWidth(el("swapBar"), swapPct);
    setText(el("swapText"), fmtGiB(s.mem.swapUsedKb) + " / " + fmtGiB(s.mem.swapTotalKb));

    setText(el("dirtyText"), (s.mem.dirtyKb / 1024).toFixed(1) + " MB");
    setText(el("cpuText"), s.cpu.littleMhz + " / " + s.cpu.bigMhz + " MHz");
    setText(el("gpuCurText"), s.gpu.backend === "none" ? "N/A" : Math.round(s.gpu.curKhz / 1000) + " MHz");
    setText(el("netBadge"), s.net.cc || "default");
    setText(el("ioBadge"), (s.io.scheduler || "?") + " · " + s.io.readAheadKb + "K");
    setText(el("zramBadge"), s.zram.active ? (s.zram.algo || "?") : "off");

    // Info tab
    setText(el("infoVer"), s.version);
    setText(el("infoModel"), s.model || "unknown");
    setText(el("infoDevice"), s.device || "unknown");
    setText(el("infoKernel"), s.kernel || "unknown");
    setText(el("infoCma"), Math.round(s.mem.cmaTotalKb / 1024) + " MB");
    setText(el("netQdiscInfo"), "Active qdisc: " + (s.net.qdisc || "unknown"));

    setText(el("gpuBackendBadge"), s.gpu.backend === "none" ? "unsupported" : s.gpu.backend);
    setClass(
      el("gpuBackendBadge"),
      "pill " + (s.gpu.backend === "none" ? "pill-muted" : (s.gpu.enabled ? "pill-ok" : "pill-muted"))
    );

    if (!formHydrated) {
      hydrateForms(s);
      formHydrated = true;
    }
  }

  function hydrateForms(s) {
    el("inZramSize").value = String(s.zram.diskBytes || 3221225472);
    if (s.zram.availAlgos && s.zram.availAlgos.length) {
      fillSelect(el("inZramAlgo"), s.zram.availAlgos, null, s.zram.algo);
    }
    el("inZramStreams").value = s.zram.streams || 4;

    el("inSwap").value = s.vm.swappiness;
    setText(el("valSwap"), s.vm.swappiness);
    el("inVfs").value = s.vm.vfsCachePressure;
    setText(el("valVfs"), s.vm.vfsCachePressure);
    el("inDirtyMb").value = Math.round(s.vm.dirtyBytes / 1048576) || 64;
    el("inDirtyBgMb").value = Math.round(s.vm.dirtyBgBytes / 1048576) || 16;
    el("inDirtyExpire").value = s.vm.dirtyExpire;
    el("inDirtyWb").value = s.vm.dirtyWriteback;
    el("inMinFree").value = s.vm.minFreeKb;
    el("inExtraFree").value = s.vm.extraFreeKb;
    el("inWatermark").value = s.vm.watermarkScale;
    el("inStatInt").value = s.vm.statInterval;

    el("inLmkProfile").value = s.lmk.profile || "daily";
    setText(
      el("lmkInfo"),
      s.lmk.psiSupported
        ? "Live props: partial " + (s.lmk.partialMs || "—") + "ms / complete " + (s.lmk.completeMs || "—") + "ms (reboot updates lmkd)."
        : "Kernel lacks /proc/pressure/memory (PSI LMKD unsupported)."
    );

    if (s.io.availSched && s.io.availSched.length) {
      fillSelect(el("inIoSched"), s.io.availSched, null, s.io.scheduler);
    }
    el("inReadAhead").value = s.io.readAheadKb;
    el("inNrReq").value = s.io.nrRequests;
    el("swReapply").checked = !!s.reapplyOnBoot;

    if (s.net.availCc && s.net.availCc.length) {
      fillSelect(el("inNetCc"), s.net.availCc, null, s.net.cc);
    }

    el("swGpu").checked = !!s.gpu.enabled;
    el("gpuControls").classList.toggle("disabled-area", !s.gpu.enabled || s.gpu.backend === "none");
    if (s.gpu.availKhz && s.gpu.availKhz.length) {
      fillSelect(el("inGpuMin"), s.gpu.availKhz, (khz) => Math.round(khz / 1000) + " MHz", s.gpu.cfgMinKhz);
      fillSelect(el("inGpuMax"), s.gpu.availKhz, (khz) => Math.round(khz / 1000) + " MHz", s.gpu.cfgMaxKhz);
    }
  }

  async function refresh(forceHydrate = false, manual = false) {
    if (pollInFlight && !forceHydrate && !manual) return;
    pollInFlight = true;
    const r = el("btnRefresh");
    if (manual && r) r.classList.add("spinning");
    if (forceHydrate) formHydrated = false;
    try {
      const s = await apiJson("status");
      renderStatus(s);
    } finally {
      pollInFlight = false;
      if (manual && r) setTimeout(() => r.classList.remove("spinning"), 260);
    }
  }

  function startPolling() {
    stopPolling();
    pollTimer = setInterval(() => {
      if (!document.hidden) refresh(false, false);
    }, 3000);
  }

  function stopPolling() {
    if (pollTimer) {
      clearInterval(pollTimer);
      pollTimer = null;
    }
  }

  document.addEventListener("visibilitychange", () => {
    if (!document.hidden) refresh(false, false);
  });

  // Ripple interaction on touch/click (skipped when reduced motion is enabled)
  document.addEventListener("pointerdown", (e) => {
    if (reducedMotion && reducedMotion.matches) return;
    const host = e.target.closest(".ripple");
    if (!host || host.disabled) return;
    const rect = host.getBoundingClientRect();
    const ink = document.createElement("span");
    ink.className = "ripple-ink";
    const size = Math.max(rect.width, rect.height);
    ink.style.width = ink.style.height = size + "px";
    ink.style.left = (e.clientX - rect.left - size / 2) + "px";
    ink.style.top = (e.clientY - rect.top - size / 2) + "px";
    host.appendChild(ink);
    setTimeout(() => ink.remove(), 380);
  }, { passive: true });

  /* Smooth and responsive tab navigation */
  document.querySelectorAll(".nav-btn").forEach((button) => {
    button.addEventListener("click", () => {
      const tab = button.dataset.tab;

      document.querySelectorAll(".nav-btn").forEach((item) => {
        const active = item === button;
        item.classList.toggle("active", active);
        item.setAttribute("aria-selected", String(active));
      });

      document.querySelectorAll(".panel").forEach((panel) => {
        panel.classList.toggle(
          "active",
          panel.id === "tab-" + tab
        );
      });
    });
  });

  // Sliders live readout
  el("inSwap").addEventListener("input", (e) => { setText(el("valSwap"), e.target.value); });
  el("inVfs").addEventListener("input", (e) => { setText(el("valVfs"), e.target.value); });

  /* Instant input feedback */
  const tuneInputs = document.querySelectorAll(
    "#tab-tune input, #tab-tune select"
  );
  tuneInputs.forEach((input) => {
    const update = () => {
      input.classList.add("is-dirty");
    };

    input.addEventListener("input", update);
    input.addEventListener("change", update);
  });

  /* Clear edited indicators after successful apply */
  function clearEditedInputs() {
    tuneInputs.forEach((input) => {
      input.classList.remove("is-dirty");
    });
  }

  // GPU toggle
  el("swGpu").addEventListener("change", (e) => {
    const noBackend = lastState && lastState.gpu.backend === "none";
    el("gpuControls").classList.toggle("disabled-area", !e.target.checked || noBackend);
  });

  // Profile switches
  document.querySelectorAll(".profile-card").forEach((btn) => {
    btn.addEventListener("click", async () => {
      if (btn.disabled) return;
      document.querySelectorAll(".profile-card").forEach((x) => { x.disabled = true; });
      try {
        const res = await apiJson("set_profile", btn.dataset.profile);
        showToast(res.message || "Profile updated", res.ok ? (res.needsReboot ? "reboot" : "live") : "err");
        if (res.ok) clearEditedInputs();
        await refresh(true, false);
      } finally {
        document.querySelectorAll(".profile-card").forEach((x) => { x.disabled = false; });
      }
    });
  });

  el("btnRefresh").addEventListener("click", () => refresh(false, true));
  el("btnVerify").addEventListener("click", () => withBtnLock(el("btnVerify"), async () => {
    const res = await apiCall("verify");
    setText(el("verifyOut"), res.stdout.trim() || res.stderr.trim() || "No output.");
    showToast("Live audit complete (no reboot needed)", "live");
  }));

  el("btnCompact").addEventListener("click", () => withBtnLock(el("btnCompact"), async () => {
    const res = await apiJson("compact_mem");
    showToast(res.message, res.ok ? "live" : "err");
  }));

  el("btnDropCache").addEventListener("click", () => withBtnLock(el("btnDropCache"), async () => {
    const res = await apiJson("drop_caches");
    showToast(res.message, res.ok ? "live" : "err");
    await refresh(false, false);
  }));

  el("btnApplyZram").addEventListener("click", () => withBtnLock(el("btnApplyZram"), async () => {
    const res = await apiJson("set_zram", el("inZramSize").value, el("inZramAlgo").value, el("inZramStreams").value);
    showToast(res.message, res.ok ? (res.needsReboot ? "reboot" : "live") : "err");
    if (res.ok) clearEditedInputs();
    await refresh(true, false);
  }));

  el("btnApplyVm").addEventListener("click", () => withBtnLock(el("btnApplyVm"), async () => {
    const res = await apiJson(
      "set_vm",
      el("inSwap").value, el("inVfs").value,
      el("inDirtyMb").value, el("inDirtyBgMb").value,
      el("inDirtyExpire").value, el("inDirtyWb").value,
      el("inMinFree").value, el("inExtraFree").value,
      el("inWatermark").value, el("inStatInt").value
    );
    showToast(res.message, res.ok ? "live" : "err");
    if (res.ok) clearEditedInputs();
    await refresh(true, false);
  }));

  el("btnApplyLmk").addEventListener("click", () => withBtnLock(el("btnApplyLmk"), async () => {
    const res = await apiJson("set_lmk", el("inLmkProfile").value);
    showToast(res.message, res.ok ? "reboot" : "err");
    if (res.ok) clearEditedInputs();
    await refresh(true, false);
  }));

  el("btnApplyIo").addEventListener("click", () => withBtnLock(el("btnApplyIo"), async () => {
    const r1 = await apiJson("set_reapply", el("swReapply").checked ? "1" : "0");
    const r2 = await apiJson("set_io", el("inIoSched").value, el("inReadAhead").value, el("inNrReq").value);
    const ok = r1.ok && r2.ok;
    showToast(ok ? r2.message : (r2.message || r1.message), ok ? "live" : "err");
    if (ok) clearEditedInputs();
    await refresh(true, false);
  }));

  el("btnApplyNet").addEventListener("click", () => withBtnLock(el("btnApplyNet"), async () => {
    const res = await apiJson("set_net", el("inNetCc").value);
    showToast(res.message, res.ok ? "live" : "err");
    if (res.ok) clearEditedInputs();
    await refresh(true, false);
  }));

  el("btnApplyGpu").addEventListener("click", () => withBtnLock(el("btnApplyGpu"), async () => {
    const en = el("swGpu").checked ? "1" : "0";
    const mn = el("inGpuMin").value || "0";
    const mx = el("inGpuMax").value || "0";
    const res = await apiJson("set_gpu", en, mn, mx);
    showToast(res.message, res.ok ? "live" : "err");
    if (res.ok) clearEditedInputs();
    await refresh(true, false);
  }));

  el("btnCheckUpdate").addEventListener("click", () => withBtnLock(el("btnCheckUpdate"), async () => {
    setText(el("updStatus"), "Checking…");
    const res = await apiJson("check_update");
    if (!res.ok) {
      setText(el("updStatus"), "Failed");
      setText(el("updChangelog"), res.message || "Update check failed.");
      el("btnDownloadUpdate").classList.add("hidden");
      showToast(res.message || "Update check failed", "err");
      return;
    }
    const localVc = (lastState && Number(lastState.versionCode)) || 0;
    const remoteVc = Number(res.versionCode) || 0;
    setText(el("updLatest"), res.version || "—");
    setText(el("updChangelog"), res.changelog || "No remote changelog returned.");
    if (remoteVc > localVc && res.zipUrl) {
      setText(el("updStatus"), "Update available!");
      el("btnDownloadUpdate").href = res.zipUrl;
      el("btnDownloadUpdate").classList.remove("hidden");
      showToast("New version available: " + res.version, "live");
    } else {
      setText(el("updStatus"), "Up to date");
      el("btnDownloadUpdate").classList.add("hidden");
      showToast("Already on latest version", "live");
    }
  }));

  // Reboot modal
  const openReboot = () => el("rebootModal").classList.remove("hidden");
  const closeReboot = () => el("rebootModal").classList.add("hidden");
  el("btnReboot").addEventListener("click", openReboot);
  el("btnBannerReboot").addEventListener("click", openReboot);
  el("btnCancelReboot").addEventListener("click", closeReboot);
  el("rebootModal").addEventListener("click", (e) => {
    if (e.target === el("rebootModal")) closeReboot();
  });
  el("btnConfirmReboot").addEventListener("click", async () => {
    closeReboot();
    showToast("Rebooting device…", "reboot");
    await apiCall("reboot");
  });

  // Boot
  (async () => {
    await refresh(true, false);
    const cl = await apiCall("local_changelog");
    setText(el("localChangelog"), cl.stdout.trim() || "No changelog.");
    startPolling();
  })();
})();
