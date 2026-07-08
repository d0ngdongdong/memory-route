import { formatMemoryTime, getPrimaryMedia, getUserById } from "../utils/travelData.js";

export default function MemoryCard({ memory, users, isSelected, onSelect, onOpenMedia }) {
  const media = getPrimaryMedia(memory);
  const author = getUserById(users, memory.authorId);

  return (
    <article
      className={`memory-card ${isSelected ? "memory-card--selected" : ""}`}
      onClick={() => onSelect(memory.id)}
    >
      {media && (
        <button
          type="button"
          className="memory-card__media"
          onClick={(event) => {
            event.stopPropagation();
            onOpenMedia(memory);
          }}
        >
          {media.type === "video" && !media.poster ? (
            <video src={media.src} muted playsInline preload="metadata" />
          ) : (
            <img src={media.type === "video" ? media.poster : media.src} alt={media.alt} />
          )}
          {memory.media.length > 1 && (
            <span className="media-count">+{memory.media.length - 1}</span>
          )}
          {media.type === "video" && <span className="video-pill">video</span>}
        </button>
      )}

      <div className="memory-card__body">
        <div>
          <span className="memory-card__time">{formatMemoryTime(memory.capturedAt)}</span>
          <h4>{memory.place}</h4>
        </div>
        <p>{memory.note}</p>
        <footer>
          <span>{memory.address}</span>
          <strong>{author?.name ?? "알 수 없음"}</strong>
        </footer>
      </div>
    </article>
  );
}
