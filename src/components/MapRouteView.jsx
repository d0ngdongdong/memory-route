import SelectedMemoryPanel from "./SelectedMemoryPanel.jsx";
import TravelMap from "./TravelMap.jsx";

export default function MapRouteView({ memories, selectedMemoryId, onSelectMemory }) {
  const selectedMemory =
    memories.find((memory) => memory.id === selectedMemoryId) ?? memories[0];

  if (memories.length === 0) {
    return (
      <section className="empty-panel">
        <p>지도에 표시할 순간이 아직 없어요.</p>
        <span>Memory가 추가되면 이곳에 이동 경로가 이어집니다.</span>
      </section>
    );
  }

  return (
    <section className="map-route">
      <TravelMap
        memories={memories}
        selectedMemoryId={selectedMemoryId}
        onSelectMemory={onSelectMemory}
      />
      <SelectedMemoryPanel memory={selectedMemory} />
    </section>
  );
}
