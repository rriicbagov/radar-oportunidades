// Radar de Oportunidades: carga las convocatorias desde Supabase.
// Si Supabase no responde, usa la copia data/oportunidades.json del repo.
(function () {
  "use strict";
  var SUPABASE_URL = "https://mkagnkpipgcuhxwqkcfd.supabase.co";
  var SUPABASE_KEY = "sb_publishable_d4vlBmzCSd0zTwA2uC1TSA_SGcjMI9C"; // clave publicable: solo permite leer
  var consulta = SUPABASE_URL + "/rest/v1/radar_oportunidades?select=data&order=orden.asc";
  function respaldo() { return fetch("data/oportunidades.json"); }
  window.radarFetch = function () {
    var ctrl = typeof AbortController === "function" ? new AbortController() : null;
    var corte = ctrl ? setTimeout(function () { ctrl.abort(); }, 8000) : null;
    return fetch(consulta, { headers: { apikey: SUPABASE_KEY }, signal: ctrl ? ctrl.signal : undefined })
      .then(function (r) { if (!r.ok) throw new Error(r.status); return r.json(); })
      .then(function (filas) {
        if (corte) clearTimeout(corte);
        if (!Array.isArray(filas) || !filas.length) throw new Error("sin datos");
        var datos = filas.map(function (f) { return f.data; });
        return new Response(JSON.stringify(datos), { headers: { "Content-Type": "application/json" } });
      })
      .catch(function () { if (corte) clearTimeout(corte); return respaldo(); });
  };
})();
