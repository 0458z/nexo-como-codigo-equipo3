// Prueba de carga del portal de trazabilidad (Integrante C · U2 Rendimiento) con k6.
// Escalones de tasa de llegada (peticiones por segundo) para encontrar el umbral de capacidad.
// Lo ejecuta tests/carga/ejecutar-carga.sh dentro de un contenedor grafana/k6 en hua-mon01.
import http from 'k6/http';
import { check } from 'k6';

const URL = __ENV.URL || 'http://10.10.40.10:8090';
const LOTES = ['CAF-2026-001', 'CAF-2026-002', 'CAN-2026-014'];   // datos de ejemplo del esquema
const ESCALONES = (__ENV.ESCALONES || '5,10,25,50,100,150,200,300').split(',').map(Number);
const DURACION = __ENV.DURACION || '40s';

export const options = {
  discardResponseBodies: true,
  scenarios: {
    escalones: {
      executor: 'ramping-arrival-rate',
      startRate: ESCALONES[0],
      timeUnit: '1s',
      preAllocatedVUs: 20,
      maxVUs: 400,
      // cada escalón: 5 s de subida + DURACION estable
      stages: ESCALONES.flatMap((r) => [{ target: r, duration: '5s' }, { target: r, duration: DURACION }]),
    },
  },
  // Objetivo de servicio (SLO) del portal: 95 % de respuestas en menos de 800 ms y menos de 1 % de errores
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<800'],
  },
  summaryTrendStats: ['avg', 'min', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

// Mezcla de uso de un consumidor que consulta un lote: 60 % API JSON, 30 % página pública, 10 % salud
export default function () {
  const lote = LOTES[Math.floor(Math.random() * LOTES.length)];
  const r = Math.random();
  let res;
  if (r < 0.6) res = http.get(`${URL}/api/consulta/${lote}`, { tags: { name: 'api_consulta' } });
  else if (r < 0.9) res = http.get(`${URL}/consulta/${lote}`, { tags: { name: 'consulta_html' } });
  else res = http.get(`${URL}/salud`, { tags: { name: 'salud' } });
  check(res, { 'respuesta 200': (x) => x.status === 200 });
}
