export default function RouteMarker({ memory, index, isSelected, position, onSelect }) {
  return (
    <button
      type="button"
      className={`fallback-marker ${isSelected ? "fallback-marker--selected" : ""}`}
      style={{ left: `${position.x}%`, top: `${position.y}%` }}
      onClick={() => onSelect(memory.id)}
      aria-label={`${index + 1}. ${memory.place}`}
    >
      {index + 1}
    </button>
  );
}
