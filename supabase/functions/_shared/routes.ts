// Road routes from Google's Routes API. The key (GOOGLE_ROUTES_API_KEY) lives
// only in function secrets: it is NOT the app's key, which is locked to the
// Android app. Without it every lookup returns null and callers fall back to a
// straight line.

export type LatLng = { lat: number; lng: number };
export type Route = { polyline: string; distanceM: number; durationS: number };

export async function computeRoute(from: LatLng, to: LatLng): Promise<Route | null> {
  const key = Deno.env.get('GOOGLE_ROUTES_API_KEY');
  if (!key) return null;
  const point = (p: LatLng) => ({ location: { latLng: { latitude: p.lat, longitude: p.lng } } });
  try {
    const res = await fetch('https://routes.googleapis.com/directions/v2:computeRoutes', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': key,
        'X-Goog-FieldMask': 'routes.polyline.encodedPolyline,routes.distanceMeters,routes.duration',
      },
      body: JSON.stringify({
        origin: point(from),
        destination: point(to),
        travelMode: 'DRIVE',
        routingPreference: 'TRAFFIC_UNAWARE', // the cheapest tier
      }),
    });
    const body = await res.json();
    const route = body?.routes?.[0];
    if (!res.ok || !route?.polyline?.encodedPolyline) {
      console.error('routes api', res.status, body?.error?.message);
      return null;
    }
    return {
      polyline: route.polyline.encodedPolyline,
      distanceM: Math.round(route.distanceMeters ?? 0),
      durationS: Math.round(parseFloat(String(route.duration ?? '0'))),
    };
  } catch (e) {
    console.error('routes api unreachable', e);
    return null;
  }
}

/** Google's encoded polyline format -> points. */
export function decodePolyline(encoded: string): LatLng[] {
  const points: LatLng[] = [];
  let i = 0, lat = 0, lng = 0;
  const next = () => {
    let shift = 0, result = 0, byte = 0;
    do {
      byte = encoded.charCodeAt(i++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20 && i < encoded.length);
    return result & 1 ? ~(result >> 1) : result >> 1;
  };
  while (i < encoded.length) {
    lat += next();
    lng += next();
    points.push({ lat: lat / 1e5, lng: lng / 1e5 });
  }
  return points;
}

/** The order's cached route, computing and saving it the first time. */
export async function ensureOrderRoute(
  db: any,
  orderId: string,
  pickup: LatLng,
  delivery: LatLng,
): Promise<string | null> {
  const { data } = await db.from('orders').select('route_polyline').eq('id', orderId).single();
  if (data?.route_polyline) return data.route_polyline;
  const route = await computeRoute(pickup, delivery);
  if (!route) return null;
  await db.from('orders').update({
    route_polyline: route.polyline,
    route_distance_m: route.distanceM,
    route_duration_s: route.durationS,
  }).eq('id', orderId);
  return route.polyline;
}
