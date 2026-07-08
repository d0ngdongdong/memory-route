import { useEffect, useRef } from "react";
import { hasGoogleMapsKey, loadGoogleMaps } from "../utils/googleMaps.js";

const DEFAULT_CENTER = { lat: 37.5665, lng: 126.978 };

export default function LocationPickerMap({ lat, lng, onChange }) {
  const containerRef = useRef(null);
  const mapRef = useRef(null);
  const markerRef = useRef(null);
  const onChangeRef = useRef(onChange);
  onChangeRef.current = onChange;

  useEffect(() => {
    if (!hasGoogleMapsKey()) return undefined;

    let cancelled = false;

    loadGoogleMaps()
      .then((maps) => {
        if (cancelled || !containerRef.current || mapRef.current) return;

        const map = new maps.Map(containerRef.current, {
          center: DEFAULT_CENTER,
          zoom: 14,
          mapTypeControl: false,
          streetViewControl: false,
          fullscreenControl: false,
          clickableIcons: false
        });
        const marker = new maps.Marker({ map, position: DEFAULT_CENTER, draggable: true });

        const report = (position) => {
          onChangeRef.current({
            lat: Number(position.lat().toFixed(6)),
            lng: Number(position.lng().toFixed(6))
          });
        };

        map.addListener("click", (event) => {
          marker.setPosition(event.latLng);
          report(event.latLng);
        });
        marker.addListener("dragend", () => report(marker.getPosition()));

        mapRef.current = map;
        markerRef.current = marker;
      })
      .catch(() => {});

    return () => {
      cancelled = true;
    };
  }, []);

  useEffect(() => {
    const parsedLat = Number(lat);
    const parsedLng = Number(lng);
    if (!mapRef.current || !Number.isFinite(parsedLat) || !Number.isFinite(parsedLng)) return;
    if (lat === "" || lng === "") return;

    const position = { lat: parsedLat, lng: parsedLng };
    markerRef.current?.setPosition(position);
    mapRef.current.panTo(position);
  }, [lat, lng]);

  if (!hasGoogleMapsKey()) {
    return (
      <div className="location-picker location-picker--empty">
        Google Maps API 키(VITE_GOOGLE_MAPS_API_KEY)를 설정하면 지도에서 위치를 고를 수
        있습니다.
      </div>
    );
  }

  return <div ref={containerRef} className="location-picker" />;
}
