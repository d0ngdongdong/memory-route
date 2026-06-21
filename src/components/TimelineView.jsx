import { groupMemoriesByDay } from "../utils/travelData.js";
import MemoryCard from "./MemoryCard.jsx";

export default function TimelineView({
  trip,
  memories,
  users,
  selectedMemoryId,
  onSelectMemory,
  onOpenMedia
}) {
  const groups = groupMemoriesByDay(memories, trip);

  if (memories.length === 0) {
    return (
      <section className="empty-panel">
        <p>아직 남긴 순간이 없어요.</p>
        <span>사진 한 장과 짧은 메모로 첫 기억을 시작할 수 있어요.</span>
      </section>
    );
  }

  return (
    <div className="timeline">
      {groups.map((group) => (
        <section className="timeline-day" key={group.day}>
          {groups.length > 1 && <h3>Day {group.day}</h3>}
          <div className="timeline-day__items">
            {group.memories.map((memory) => (
              <MemoryCard
                key={memory.id}
                memory={memory}
                users={users}
                isSelected={memory.id === selectedMemoryId}
                onSelect={onSelectMemory}
                onOpenMedia={onOpenMedia}
              />
            ))}
          </div>
        </section>
      ))}
    </div>
  );
}
