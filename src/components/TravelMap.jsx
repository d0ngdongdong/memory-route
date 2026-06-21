import { useEffect, useMemo, useRef, useState } from "react";
import RouteMarker from "./RouteMarker.jsx";
import RoutePolyline from "./RoutePolyline.jsx";

const GOOGLE_MAPS_API_KEY = import.meta.env.VITE_GOOGLE_MAPS_API_KEY;

let googleMapsPromise;

function loadGoogleMaps() {
  if (window.google?.maps) return Promise.resolve(window.google.maps);
  if (googleMapsPromise) return googleMapsPromise;

  googleMapsPromise = new Promise((resolve, reject) => {
    const script = document.createElement("script");
    script.src = `https://maps.googleapis.com/maps/api/js?key=${GOOGLE_MAPS_API_KEY}&v=weekly`;
    script.async = true;
    script.defer = true;
    script.onload = () => resolve(window.google.maps);
    script.onerror = () => reject(new Error("Google Maps script failed to load"));
    document.head.appendChild(script);
  });

  return googleMapsPromise;
}

function getFallbackPoints(memories) {
  const lats = memories.map((memory) => memory.lat);
  const lngs = memories.map((memory) => memory.lng);
  const minLat = Math.min(...lats);
  const maxLat = Math.max(...lats);
  const minLng = Math.min(...lngs);
  const maxLng = Math.max(...lngs);
  const latRange = maxLat - minLat || 1;
  const lngRange = maxLng - minLng || 1;

  return memories.map((memory) => ({
    id: memory.id,
    x: 12 + ((memory.lng - minLng) / lngRange) * 76,
    y: 88 - ((memory.lat - minLat) / latRange) * 76
  }));
}

export default function TravelMap({ memories, selectedMemoryId, onSelectMemory }) {
  const mapRef = useRef(null);
  const [useFallback, setUseFallback] = useState(!GOOGLE_MAPS_API_KEY);
  const fallbackPoints = useMemo(() => getFallbackPoints(memories), [memories]);

  useEffect(() => {
    if (!GOOGLE_MAPS_API_KEY || memories.length === 0) return undefined;

    let map;
    let polyline;
    const markers = [];
    let cancelled = false;

    loadGoogleMaps()
      .then((maps) => {
        if (cancelled || !mapRef.current) return;

        const center = { lat: memories[0].lat, lng: memories[0].lng };
        map = new maps.Map(mapRef.current, {
          center,
          zoom: 13,
          mapTypeControl: false,
          streetViewControl: false,
          fullscreenControl: false,
          clickableIcons: false,
          styles: [
            { featureType: "poi.business", stylers: [{ visibility: "off" }] },
            { featureType: "transit", stylers: [{ saturation: -40 }] },
            { featureType: "water", stylers: [{ color: "#c7dce8" }] },
            { featureType: "landscape", stylers: [{ color: "#f3eadc" }] }
          ]
        });

        const bounds = new maps.LatLngBounds();
        const routePath = memories.map((memory, index) => {
          const position = { lat: memory.lat, lng: memory.lng };
          bounds.extend(position);

          const marker = new maps.Marker({
            position,
            map,
            title: memory.place,
            label: {
              text: String(index + 1),
              color: "#6b4f3f",
              fontWeight: "700"
            }
          });

          marker.addListener("click", () => onSelectMemory(memory.id));
          markers.push(marker);
          return position;
        });

        polyline = new maps.Polyline({
          path: routePath,
          geodesic: true,
          strokeColor: "#c98268",
          strokeOpacity: 0.9,
          strokeWeight: 4,
          map
        });

        map.fitBounds(bounds, 64);
      })
      .catch(() => setUseFallback(true));

    return () => {
      cancelled = true;
      markers.forEach((marker) => marker.setMap(null));
      polyline?.setMap(null);
    };
  }, [memories, onSelectMemory]);

  if (useFallback) {
    return (
      <div className="fallback-map">
        <RoutePolyline points={fallbackPoints} />
        {memories.map((memory, index) => {
          const position = fallbackPoints.find((point) => point.id === memory.id);

          return (
            <RouteMarker
              key={memory.id}
              memory={memory}
              index={index}
              position={position}
              isSelected={memory.id === selectedMemoryId}
              onSelect={onSelectMemory}
            />
          );
        })}
        <div className="fallback-map__note">
          Google Maps API 키를 설정하면 실제 지도로 표시됩니다.
        </div>
      </div>
    );
  }

  return <div className="google-map" ref={mapRef} />;
}
