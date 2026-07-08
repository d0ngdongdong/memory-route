import { formatMemoryTime, getPrimaryMedia } from "../utils/travelData.js";

export default function SelectedMemoryPanel({ memory }) {
  if (!memory) {
    return (
      <aside className="selected-memory selected-memory--empty">
        <p>지도 위 마커를 선택해보세요.</p>
      </aside>
    );
  }

  const media = getPrimaryMedia(memory);

  return (
    <aside className="selected-memory">
      {media &&
        (media.type === "video" && !media.poster ? (
          <video src={media.src} muted playsInline preload="metadata" />
        ) : (
          <img src={media.type === "video" ? media.poster : media.src} alt={media.alt} />
        ))}
      <div>
        <span>{formatMemoryTime(memory.capturedAt)}</span>
        <h4>{memory.place}</h4>
        <p>{memory.note}</p>
      </div>
    </aside>
  );
}
