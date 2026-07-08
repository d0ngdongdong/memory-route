import { useCallback, useEffect, useState } from "react";

export default function useCurrentPosition() {
  const [position, setPosition] = useState(null);
  const [status, setStatus] = useState(
    "geolocation" in navigator ? "loading" : "unsupported"
  );

  const locate = useCallback(() => {
    if (!("geolocation" in navigator)) {
      setStatus("unsupported");
      return;
    }

    setStatus("loading");
    navigator.geolocation.getCurrentPosition(
      (result) => {
        setPosition({
          lat: Number(result.coords.latitude.toFixed(6)),
          lng: Number(result.coords.longitude.toFixed(6))
        });
        setStatus("ready");
      },
      () => setStatus("denied"),
      { enableHighAccuracy: true, timeout: 10000, maximumAge: 60000 }
    );
  }, []);

  useEffect(() => {
    locate();
  }, [locate]);

  return { position, status, locate };
}
