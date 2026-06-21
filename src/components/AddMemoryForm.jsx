import { useState } from "react";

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
  note: "",
  mediaType: "photo",
  mediaUrl: "",
  mediaAlt: "",
  durationSec: "8"
};

export default function AddMemoryForm({ trip, currentUser, onAddMemory }) {
  const [form, setForm] = useState(initialForm);

  function updateField(field, value) {
    setForm((current) => ({ ...current, [field]: value }));
  }

  function handleSubmit(event) {
    event.preventDefault();
    if (!form.place.trim() || !form.note.trim() || !form.lat || !form.lng) return;
    onAddMemory(form);
    setForm({ ...initialForm, capturedAt: getDefaultDateTime() });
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
        <div className="form-grid">
          <label>
            위도
            <input
              inputMode="decimal"
              value={form.lat}
              onChange={(event) => updateField("lat", event.target.value)}
              placeholder="41.4036"
            />
          </label>
          <label>
            경도
            <input
              inputMode="decimal"
              value={form.lng}
              onChange={(event) => updateField("lng", event.target.value)}
              placeholder="2.1744"
            />
          </label>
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
        <div className="form-grid">
          <label>
            미디어 타입
            <select
              value={form.mediaType}
              onChange={(event) => updateField("mediaType", event.target.value)}
            >
              <option value="photo">photo</option>
              <option value="video">video</option>
            </select>
          </label>
          <label>
            영상 길이(초)
            <input
              inputMode="numeric"
              value={form.durationSec}
              onChange={(event) => updateField("durationSec", event.target.value)}
              disabled={form.mediaType !== "video"}
            />
          </label>
        </div>
        <label>
          이미지 / 썸네일 URL
          <input
            value={form.mediaUrl}
            onChange={(event) => updateField("mediaUrl", event.target.value)}
            placeholder="비워두면 기본 이미지 사용"
          />
        </label>
        <label>
          이미지 설명
          <input
            value={form.mediaAlt}
            onChange={(event) => updateField("mediaAlt", event.target.value)}
            placeholder="접근성을 위한 짧은 설명"
          />
        </label>
        <button type="submit" className="primary-button">
          Memory 저장하기
        </button>
      </form>
    </section>
  );
}
