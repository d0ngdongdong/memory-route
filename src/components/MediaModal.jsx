export default function MediaModal({ memory, onClose }) {
  if (!memory) return null;

  return (
    <div className="modal-backdrop" role="presentation" onClick={onClose}>
      <section
        className="media-modal"
        role="dialog"
        aria-modal="true"
        aria-label={`${memory.place} 미디어`}
        onClick={(event) => event.stopPropagation()}
      >
        <button type="button" className="modal-close" onClick={onClose}>
          닫기
        </button>
        <div className="media-modal__grid">
          {memory.media.map((media) => (
            <figure key={media.id}>
              {media.type === "video" && media.src ? (
                <video src={media.src} poster={media.poster} controls />
              ) : (
                <img src={media.type === "video" ? media.poster : media.src} alt={media.alt} />
              )}
              <figcaption>
                {media.alt}
                {media.type === "video" && media.durationSec
                  ? ` · ${media.durationSec}초 영상`
                  : ""}
              </figcaption>
            </figure>
          ))}
        </div>
      </section>
    </div>
  );
}
