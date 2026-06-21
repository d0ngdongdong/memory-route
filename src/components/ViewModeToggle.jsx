export default function ViewModeToggle({ viewMode, onChange }) {
  return (
    <div className="view-toggle" aria-label="보기 모드 선택">
      <button
        type="button"
        className={viewMode === "timeline" ? "is-active" : ""}
        onClick={() => onChange("timeline")}
      >
        시간으로 보기
      </button>
      <button
        type="button"
        className={viewMode === "map" ? "is-active" : ""}
        onClick={() => onChange("map")}
      >
        지도로 보기
      </button>
    </div>
  );
}
