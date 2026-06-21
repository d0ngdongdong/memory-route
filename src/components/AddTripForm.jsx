import { useState } from "react";

const initialForm = {
  title: "",
  subtitle: "",
  startDate: new Date().toISOString().slice(0, 10),
  endDate: new Date().toISOString().slice(0, 10),
  location: "",
  coverImage: ""
};

export default function AddTripForm({ onAddTrip }) {
  const [form, setForm] = useState(initialForm);

  function updateField(field, value) {
    setForm((current) => ({ ...current, [field]: value }));
  }

  function handleSubmit(event) {
    event.preventDefault();
    if (!form.title.trim() || !form.location.trim() || !form.startDate) return;
    onAddTrip(form);
    setForm(initialForm);
  }

  return (
    <section className="form-card">
      <div className="section-heading">
        <p className="eyebrow">New trip</p>
        <h3>새 여행 만들기</h3>
      </div>
      <form className="stack-form" onSubmit={handleSubmit}>
        <label>
          여행 제목
          <input
            value={form.title}
            onChange={(event) => updateField("title", event.target.value)}
            placeholder="예: 바르셀로나 여름 여행"
          />
        </label>
        <label>
          짧은 설명
          <input
            value={form.subtitle}
            onChange={(event) => updateField("subtitle", event.target.value)}
            placeholder="이 여행을 한 문장으로 남겨보세요"
          />
        </label>
        <div className="form-grid">
          <label>
            시작일
            <input
              type="date"
              value={form.startDate}
              onChange={(event) => updateField("startDate", event.target.value)}
            />
          </label>
          <label>
            종료일
            <input
              type="date"
              value={form.endDate}
              onChange={(event) => updateField("endDate", event.target.value)}
            />
          </label>
        </div>
        <label>
          도시 / 국가
          <input
            value={form.location}
            onChange={(event) => updateField("location", event.target.value)}
            placeholder="예: Barcelona, Spain"
          />
        </label>
        <label>
          커버 이미지 URL
          <input
            value={form.coverImage}
            onChange={(event) => updateField("coverImage", event.target.value)}
            placeholder="비워두면 기본 이미지 사용"
          />
        </label>
        <button type="submit" className="primary-button">
          Trip 만들기
        </button>
      </form>
    </section>
  );
}
