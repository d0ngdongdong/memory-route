import { useEffect, useMemo, useState } from "react";
import { formatDateRange } from "../utils/travelData.js";
import MapRouteView from "./MapRouteView.jsx";
import MediaModal from "./MediaModal.jsx";
import TimelineView from "./TimelineView.jsx";
import ViewModeToggle from "./ViewModeToggle.jsx";

export default function TravelViewer({
  trip,
  memories,
  users,
  viewMode = "timeline",
  onViewModeChange
}) {
  const [selectedMemoryId, setSelectedMemoryId] = useState(memories[0]?.id);
  const [mediaMemory, setMediaMemory] = useState(null);
  const selectedMemory = useMemo(
    () => memories.find((memory) => memory.id === selectedMemoryId),
    [memories, selectedMemoryId]
  );

  useEffect(() => {
    setSelectedMemoryId(memories[0]?.id);
  }, [trip.id, memories]);

  return (
    <section className="travel-viewer">
      <header className="travel-viewer__header">
        <div>
          <p className="eyebrow">{formatDateRange(trip.startDate, trip.endDate)}</p>
          <h2>{trip.title}</h2>
          <p>{trip.subtitle}</p>
        </div>
        <ViewModeToggle viewMode={viewMode} onChange={onViewModeChange} />
      </header>

      {selectedMemory && (
        <div className="travel-viewer__selected">
          <span>Selected memory</span>
          <strong>{selectedMemory.place}</strong>
        </div>
      )}

      {viewMode === "timeline" ? (
        <TimelineView
          trip={trip}
          memories={memories}
          users={users}
          selectedMemoryId={selectedMemoryId}
          onSelectMemory={setSelectedMemoryId}
          onOpenMedia={setMediaMemory}
        />
      ) : (
        <MapRouteView
          memories={memories}
          selectedMemoryId={selectedMemoryId}
          onSelectMemory={setSelectedMemoryId}
        />
      )}

      <MediaModal memory={mediaMemory} onClose={() => setMediaMemory(null)} />
    </section>
  );
}
