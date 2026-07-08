import { useEffect, useRef, useState } from "react";
import useCurrentPosition from "../hooks/useCurrentPosition.js";
import { hasGoogleMapsKey, reverseGeocode } from "../utils/googleMaps.js";
import { processMediaFile } from "../utils/mediaFiles.js";
import LocationPickerMap from "./LocationPickerMap.jsx";

function getDefaultDateTime() {
  const now = new Date();
  now.setMinutes(now.getMinutes() - now.getTimezoneOffset());
  return now.toISOString().slice(0, 16);
}

const initialForm = {
  capturedAt: getDefaultDateTime(),
  timeSource: "current",
  place: "",
  address: "",
  lat: "",
  lng: "",
  locationSource: "manual",
  note: "",
  mediaAlt: ""
};

const GEO_STATUS_MESSAGES = {
  loading: "현재 위치를 확인하는 중...",
  denied: "위치 권한이 거부되어 직접 입력이 필요해요.",
  unsupported: "이 브라우저는 위치 확인을 지원하지 않아요."
};

export default function AddMemoryForm({ trip, currentUser, onAddMemory }) {
  const [form, setForm] = useState(initialForm);
  const [mediaItems, setMediaItems] = useState([]);
  const [mediaError, setMediaError] = useState("");
  const [isProcessingMedia, setIsProcessingMedia] = useState(false);
  const fileInputRef = useRef(null);
  const { position, status: geoStatus, locate } = useCurrentPosition();
  const locationTouchedRef = useRef(false);

  function updateField(field, value) {
    setForm((current) => ({ ...current, [field]: value }));
  }

  function applyCoordinates(lat, lng, source) {
    setForm((current) => ({ ...current, lat: String(lat), lng: String(lng), locationSource: source }));

    if (hasGoogleMapsKey()) {
      reverseGeocode(lat, lng)
        .then((address) => {
          if (!address) return;
          setForm((current) => (current.address.trim() ? current : { ...current, address }));
        })
        .catch(() => {});
    }
  }

  // 기본 위치는 현재 디바이스 위치. 사용자가 직접 위치를 만지기 전까지만 채워 넣는다.
  useEffect(() => {
    if (!position || locationTouchedRef.current) return;
    applyCoordinates(position.lat, position.lng, "gps");
  }, [position]);

  async function handleFilesSelected(event) {
    const files = Array.from(event.target.files ?? []);
    event.target.value = "";
    if (files.length === 0) return;

    setMediaError("");
    setIsProcessingMedia(true);
    try {
      const processed = [];
      for (const file of files) {
        processed.push(await processMediaFile(file));
      }
      setMediaItems((current) => [...current, ...processed]);
    } catch (error) {
      setMediaError(error.message);
    } finally {
      setIsProcessingMedia(false);
    }
  }

  function removeMediaItem(index) {
    setMediaItems((current) => current.filter((_, itemIndex) => itemIndex !== index));
  }

  function handleSubmit(event) {
    event.preventDefault();
    if (!form.place.trim() || !form.note.trim() || !form.lat || !form.lng) return;
    onAddMemory({ ...form, media: mediaItems });
    setForm({ ...initialForm, capturedAt: getDefaultDateTime() });
    setMediaItems([]);
    setMediaError("");
    locationTouchedRef.current = false;
    locate();
  }

  return (
    <section className="form-card">
      <div className="section-heading">
        <p className="eyebrow">New memory</p>
        <h3>순간 남기기</h3>
        <span>
          {trip.title}에 {currentUser.name}의 기억으로 저장됩니다.
        </span>
      </div>

      <form className="stack-form" onSubmit={handleSubmit}>
        <label>
          장소명
          <input
            value={form.place}
            onChange={(event) => updateField("place", event.target.value)}
            placeholder="예: Sagrada Familia"
          />
        </label>
        <label>
          주소
          <input
            value={form.address}
            onChange={(event) => updateField("address", event.target.value)}
            placeholder="예: Barcelona, Spain"
          />
        </label>

        <div className="location-field">
          <div className="location-field__header">
            <span>위치</span>
            <button
              type="button"
              className="ghost-button"
              onClick={() => {
                locationTouchedRef.current = false;
                locate();
              }}
              disabled={geoStatus === "loading"}
            >
              {geoStatus === "loading" ? "위치 확인 중..." : "현재 위치로"}
            </button>
          </div>
          {GEO_STATUS_MESSAGES[geoStatus] && (
            <p className="field-hint">{GEO_STATUS_MESSAGES[geoStatus]}</p>
          )}
          <LocationPickerMap
            lat={form.lat}
            lng={form.lng}
            onChange={({ lat, lng }) => {
              locationTouchedRef.current = true;
              applyCoordinates(lat, lng, "map");
            }}
          />
          <div className="form-grid">
            <label>
              위도
              <input
                inputMode="decimal"
                value={form.lat}
                onChange={(event) => {
                  locationTouchedRef.current = true;
                  updateField("lat", event.target.value);
                  updateField("locationSource", "manual");
                }}
                placeholder="41.4036"
              />
            </label>
            <label>
              경도
              <input
                inputMode="decimal"
                value={form.lng}
                onChange={(event) => {
                  locationTouchedRef.current = true;
                  updateField("lng", event.target.value);
                  updateField("locationSource", "manual");
                }}
                placeholder="2.1744"
              />
            </label>
          </div>
        </div>

        <label>
          실제 추억 시간
          <input
            type="datetime-local"
            value={form.capturedAt}
            onChange={(event) => {
              updateField("capturedAt", event.target.value);
              updateField("timeSource", "manual");
            }}
          />
        </label>
        <label>
          짧은 메모
          <textarea
            rows="4"
            value={form.note}
            onChange={(event) => updateField("note", event.target.value)}
            placeholder="그 순간의 공기, 표정, 대화를 짧게 남겨보세요."
          />
        </label>

        <div className="media-field">
          <div className="location-field__header">
            <span>사진 / 영상</span>
            <button
              type="button"
              className="ghost-button"
              onClick={() => fileInputRef.current?.click()}
              disabled={isProcessingMedia}
            >
              {isProcessingMedia ? "불러오는 중..." : "기기에서 선택"}
            </button>
          </div>
          <input
            ref={fileInputRef}
            type="file"
            accept="image/*,video/*"
            multiple
            hidden
            onChange={handleFilesSelected}
          />
          {mediaError && <p className="field-error">{mediaError}</p>}
          {mediaItems.length === 0 ? (
            <p className="field-hint">
              휴대폰에 저장된 사진이나 영상을 첨부해보세요. 비워두면 기본 이미지가
              사용됩니다.
            </p>
          ) : (
            <ul className="media-preview-list">
              {mediaItems.map((item, index) => (
                <li key={`${item.fileName}-${index}`} className="media-preview">
                  {item.type === "video" && !item.poster ? (
                    <video src={item.src} muted playsInline preload="metadata" />
                  ) : (
                    <img src={item.type === "video" ? item.poster : item.src} alt={item.fileName} />
                  )}
                  {item.type === "video" && <span className="video-pill">video</span>}
                  <button
                    type="button"
                    className="media-preview__remove"
                    onClick={() => removeMediaItem(index)}
                    aria-label={`${item.fileName} 삭제`}
                  >
                    ×
                  </button>
                </li>
              ))}
            </ul>
          )}
        </div>

        <label>
          미디어 설명
          <input
            value={form.mediaAlt}
            onChange={(event) => updateField("mediaAlt", event.target.value)}
            placeholder="접근성을 위한 짧은 설명"
          />
        </label>
        <button type="submit" className="primary-button" disabled={isProcessingMedia}>
          Memory 저장하기
        </button>
      </form>
    </section>
  );
}
