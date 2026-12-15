// Radar de Oportunidades: analítica propia en Supabase (tabla public.radar_eventos).
// Sin cookies ni datos personales: cada pestaña del navegador recibe un id aleatorio que se borra al cerrarla.
// Registra visitas, fichas abiertas, clics a la convocatoria, búsquedas, pestañas y temáticas.
// Para no contar tus propias visitas en un navegador, abre el sitio una vez con ?no-medir (se vuelve a medir con ?medir).
(function () {
  "use strict";
  var SUPABASE_URL = "https://mkagnkpipgcuhxwqkcfd.supabase.co";
  var SUPABASE_KEY = "sb_publishable_d4vlBmzCSd0zTwA2uC1TSA_SGcjMI9C"; // clave publicable: solo permite registrar eventos
  var DESTINO = SUPABASE_URL + "/rest/v1/radar_eventos";
  var PESTANAS = { cooperacion: 1, becas: 1, premios: 1 };

  function guardado(tipo, clave, valor) {
    try {
      var s = window[tipo];
      if (valor === undefined) return s.getItem(clave);
      if (valor === null) s.removeItem(clave); else s.setItem(clave, valor);
    } catch (e) { return null; }
  }

  var params = new URLSearchParams(location.search);
  if (params.has("no-medir")) guardado("localStorage", "radar-no-medir", "1");
  if (params.has("medir")) guardado("localStorage", "radar-no-medir", null);

  var host = location.hostname;
  var activo = location.protocol === "https:" && host && !/^(localhost|127\.|0\.0\.0\.0)/.test(host) &&
    !/claude\.(ai|site)|claudeusercontent|anthropic/.test(host) &&
    guardado("localStorage", "radar-no-medir") !== "1" && !navigator.webdriver;
  if (!activo) return;

  var sesion = guardado("sessionStorage", "radar-sesion");
  if (!sesion) {
    sesion = (window.crypto && crypto.randomUUID) ? crypto.randomUUID()
      : Date.now().toString(36) + Math.random().toString(36).slice(2, 12);
    guardado("sessionStorage", "radar-sesion", sesion);
  }

  var corto = function (v, n) { return v == null ? null : String(v).slice(0, n || 120); };

  function enviar(tipo, datos) {
    datos = datos || {};
    var fila = {
      tipo: tipo,
      sesion: sesion,
      oportunidad: corto(datos.oportunidad),
      detalle: corto(datos.detalle),
      origen: corto(datos.origen, 40),
      dispositivo: datos.dispositivo || null,
      referente: corto(datos.referente)
    };
    try {
      fetch(DESTINO, {
        method: "POST",
        keepalive: true,
        headers: { apikey: SUPABASE_KEY, "Content-Type": "application/json", Prefer: "return=minimal" },
        body: JSON.stringify(fila)
      }).catch(function () {});
    } catch (e) { /* la analítica nunca debe romper la página */ }
  }

  function dispositivo() {
    var w = Math.min(window.innerWidth || 0, (screen && screen.width) || 9999);
    var tactil = window.matchMedia && matchMedia("(pointer: coarse)").matches;
    if (w < 768) return "movil";
    if (tactil && w < 1200) return "tableta";
    return "escritorio";
  }

  function referente() {
    var utm = params.get("utm_source") || params.get("ref");
    if (utm) return utm.toLowerCase();
    try {
      var r = document.referrer ? new URL(document.referrer).hostname.replace(/^www\./, "") : "";
      return r && r !== host ? r : null;
    } catch (e) { return null; }
  }

  var hostDe = function (url) { try { return new URL(url, location.href).hostname.replace(/^www\./, ""); } catch (e) { return null; } };
  var hashActual = function () { try { return decodeURIComponent(location.hash.slice(1)); } catch (e) { return ""; } };

  // Visita (una por carga de página) y ficha abierta desde un enlace directo.
  var h = hashActual();
  enviar("visita", { dispositivo: dispositivo(), referente: referente(), detalle: PESTANAS[h] ? h : null });
  if (h && !PESTANAS[h] && h !== "main" && h !== "lista") enviar("ficha", { oportunidad: h, origen: "enlace" });

  function alHacerClic(e) {
    var t = e.target;
    if (!t || !t.closest) return;
    // Clic a la convocatoria o a una referencia
    var a = t.closest("details.c a.go, details.c a.ref");
    if (a) {
      var ficha = a.closest("details.c");
      enviar("clic", { oportunidad: ficha && ficha.id, detalle: hostDe(a.href), origen: a.classList.contains("go") ? "principal" : "referencia" });
      return;
    }
    if (e.type !== "click") return;
    // Ficha abierta desde el listado (solo al abrirla, no al cerrarla)
    var s = t.closest("details.c > summary");
    if (s) {
      var d = s.parentElement;
      if (!d.open) enviar("ficha", { oportunidad: d.id, origen: "lista" });
      return;
    }
    // Ficha abierta desde el radar de cierres o las alertas
    var go = t.closest("[data-go]");
    if (go) {
      enviar("ficha", { oportunidad: go.getAttribute("data-go"), origen: go.classList.contains("dot") ? "radar" : "alertas" });
      return;
    }
    // Cambio de pestaña
    var tab = t.closest("#tabs [data-p]");
    if (tab) enviar("pestana", { detalle: tab.getAttribute("data-p") });
  }
  document.addEventListener("click", alHacerClic, true);
  document.addEventListener("auxclick", alHacerClic, true);

  // Búsquedas: se registra el término cuando la persona deja de escribir.
  var espera = null, ultima = "";
  document.addEventListener("input", function (e) {
    if (!e.target || e.target.id !== "search") return;
    clearTimeout(espera);
    espera = setTimeout(function () {
      var q = String(e.target.value || "").trim().replace(/\s+/g, " ").toLowerCase().slice(0, 80);
      if (q.length >= 3 && q !== ultima) { ultima = q; enviar("busqueda", { detalle: q }); }
    }, 1800);
  }, true);

  // Temática elegida en el filtro
  document.addEventListener("change", function (e) {
    if (e.target && e.target.id === "theme" && e.target.value) enviar("tematica", { detalle: e.target.value });
  }, true);
})();
