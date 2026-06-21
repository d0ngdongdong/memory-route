const DEFAULT_TRIP_COVER =
  "https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=1400&q=80";

const DEFAULT_MEMORY_IMAGE =
  "https://images.unsplash.com/photo-1494783367193-149034c05e8f?auto=format&fit=crop&w=900&q=80";

function createId(prefix) {
  return `${prefix}-${Date.now()}-${Math.random().toString(16).slice(2, 8)}`;
}

export function getInitials(name) {
  return name
    .trim()
    .split(/\s+/)
    .map((part) => part[0])
    .join("")
    .slice(0, 2)
    .toUpperCase();
}

export function createUser({ name, role = "editor" }) {
  const userName = name.trim();

  return {
    user: {
      id: createId("user"),
      name: userName,
      avatar: getInitials(userName)
    },
    role
  };
}

export function createTrip(spaceId, form) {
  return {
    id: createId("trip"),
    spaceId,
    title: form.title.trim(),
    subtitle: form.subtitle.trim() || "새롭게 남기기 시작한 여행",
    startDate: form.startDate,
    endDate: form.endDate || form.startDate,
    location: form.location.trim(),
    coverImage: form.coverImage.trim() || DEFAULT_TRIP_COVER
  };
}

export function createMemory(tripId, authorId, form) {
  const now = new Date().toISOString();
  const mediaSrc = form.mediaUrl.trim() || DEFAULT_MEMORY_IMAGE;

  return {
    id: createId("memory"),
    tripId,
    capturedAt: new Date(form.capturedAt).toISOString(),
    createdAt: now,
    updatedAt: now,
    timeSource: form.timeSource,
    locationSource: "manual",
    authorId,
    place: form.place.trim(),
    address: form.address.trim(),
    lat: Number(form.lat),
    lng: Number(form.lng),
    media: [
      {
        id: createId("media"),
        type: form.mediaType,
        src: form.mediaType === "photo" ? mediaSrc : "",
        poster: form.mediaType === "video" ? mediaSrc : undefined,
        alt: form.mediaAlt.trim() || form.place.trim(),
        durationSec: form.mediaType === "video" ? Number(form.durationSec) || 8 : undefined,
        takenAt: new Date(form.capturedAt).toISOString()
      }
    ],
    note: form.note.trim()
  };
}
