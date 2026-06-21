export function sortMemories(memories) {
  return [...memories].sort((a, b) => {
    const capturedDiff = new Date(a.capturedAt) - new Date(b.capturedAt);
    if (capturedDiff !== 0) return capturedDiff;
    return new Date(a.createdAt) - new Date(b.createdAt);
  });
}

export function getTripsForSpace(trips, spaceId) {
  return trips.filter((trip) => trip.spaceId === spaceId);
}

export function getMemoriesForTrip(memories, tripId) {
  return sortMemories(memories.filter((memory) => memory.tripId === tripId));
}

export function getUserById(users, userId) {
  return users.find((user) => user.id === userId);
}

export function getTripDay(memory, trip) {
  const tripStart = new Date(`${trip.startDate}T00:00:00`);
  const captured = new Date(memory.capturedAt);
  const diffMs = captured.setHours(0, 0, 0, 0) - tripStart.getTime();
  return Math.max(1, Math.floor(diffMs / 86400000) + 1);
}

export function groupMemoriesByDay(memories, trip) {
  return sortMemories(memories).reduce((groups, memory) => {
    const day = getTripDay(memory, trip);
    const existing = groups.find((group) => group.day === day);

    if (existing) {
      existing.memories.push(memory);
    } else {
      groups.push({ day, memories: [memory] });
    }

    return groups;
  }, []);
}

export function formatDateRange(startDate, endDate) {
  const start = new Date(`${startDate}T00:00:00`);
  const end = new Date(`${endDate}T00:00:00`);
  const formatter = new Intl.DateTimeFormat("ko-KR", {
    year: "numeric",
    month: "short",
    day: "numeric"
  });

  if (startDate === endDate) {
    return formatter.format(start);
  }

  return `${formatter.format(start)} - ${formatter.format(end)}`;
}

export function formatMemoryTime(isoDate) {
  return new Intl.DateTimeFormat("ko-KR", {
    month: "short",
    day: "numeric",
    hour: "2-digit",
    minute: "2-digit"
  }).format(new Date(isoDate));
}

export function getPrimaryMedia(memory) {
  return memory.media?.[0] ?? null;
}
