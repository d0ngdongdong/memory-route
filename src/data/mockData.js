export const users = [
  {
    id: "user-me",
    name: "나",
    avatar: "ME"
  },
  {
    id: "user-mina",
    name: "민아",
    avatar: "MA"
  },
  {
    id: "user-jun",
    name: "준",
    avatar: "JN"
  }
];

export const spaces = [
  {
    id: "space-paris-spring",
    name: "우리의 파리 여행",
    type: "group",
    description: "낯선 도시에서 함께 걸었던 길과 작은 순간들",
    coverImage:
      "https://images.unsplash.com/photo-1502602898657-3e91760cbb34?auto=format&fit=crop&w=1400&q=80",
    createdAt: "2026-06-20T20:00:00+09:00",
    members: [
      { userId: "user-me", role: "owner" },
      { userId: "user-mina", role: "editor" },
      { userId: "user-jun", role: "viewer" }
    ]
  }
];

export const trips = [
  {
    id: "trip-paris-2026",
    spaceId: "space-paris-spring",
    title: "파리 봄 여행",
    subtitle: "낯선 거리에서 함께 남긴 작은 순간들",
    startDate: "2026-04-12",
    endDate: "2026-04-16",
    location: "Paris, France",
    coverImage:
      "https://images.unsplash.com/photo-1499856871958-5b9627545d1a?auto=format&fit=crop&w=1400&q=80"
  },
  {
    id: "trip-tokyo-2026",
    spaceId: "space-paris-spring",
    title: "도쿄 밤 산책",
    subtitle: "반짝이는 간판 사이로 천천히 걸었던 밤",
    startDate: "2026-05-03",
    endDate: "2026-05-06",
    location: "Tokyo, Japan",
    coverImage:
      "https://images.unsplash.com/photo-1540959733332-eab4deabeeaf?auto=format&fit=crop&w=1400&q=80"
  }
];

export const memories = [
  {
    id: "memory-paris-1",
    tripId: "trip-paris-2026",
    capturedAt: "2026-04-12T10:25:00+02:00",
    createdAt: "2026-04-12T10:31:00+02:00",
    updatedAt: "2026-04-12T10:31:00+02:00",
    timeSource: "current",
    locationSource: "manual",
    authorId: "user-me",
    place: "Cafe de Flore",
    address: "172 Bd Saint-Germain, 75006 Paris, France",
    lat: 48.8546,
    lng: 2.3339,
    media: [
      {
        id: "media-paris-1",
        type: "photo",
        src: "https://images.unsplash.com/photo-1514933651103-005eec06c04b?auto=format&fit=crop&w=900&q=80",
        alt: "카페 테이블 위 커피와 작은 노트",
        takenAt: "2026-04-12T10:23:00+02:00"
      }
    ],
    note: "아침 햇살이 컵 가장자리에 걸려서, 오늘 하루가 이미 좋은 쪽으로 기운 것 같았다."
  },
  {
    id: "memory-paris-2",
    tripId: "trip-paris-2026",
    capturedAt: "2026-04-12T14:20:00+02:00",
    createdAt: "2026-04-12T14:25:13+02:00",
    updatedAt: "2026-04-12T14:25:13+02:00",
    timeSource: "current",
    locationSource: "manual",
    authorId: "user-mina",
    place: "Eiffel Tower",
    address: "Champ de Mars, 5 Av. Anatole France, 75007 Paris, France",
    lat: 48.8584,
    lng: 2.2945,
    media: [
      {
        id: "media-paris-2",
        type: "photo",
        src: "https://images.unsplash.com/photo-1549144511-f099e773c147?auto=format&fit=crop&w=900&q=80",
        alt: "에펠탑 앞에서 남긴 사진",
        takenAt: "2026-04-12T14:18:00+02:00"
      },
      {
        id: "media-paris-3",
        type: "video",
        src: "",
        poster:
          "https://images.unsplash.com/photo-1511739001486-6bfe10ce785f?auto=format&fit=crop&w=900&q=80",
        alt: "에펠탑 야경 영상",
        durationSec: 8,
        takenAt: "2026-04-12T14:19:00+02:00"
      }
    ],
    note: "낯선 도시 한가운데서 우리가 진짜 여행 중이라는 걸 실감했던 순간."
  },
  {
    id: "memory-paris-3",
    tripId: "trip-paris-2026",
    capturedAt: "2026-04-12T17:05:00+02:00",
    createdAt: "2026-04-12T17:08:00+02:00",
    updatedAt: "2026-04-12T17:08:00+02:00",
    timeSource: "current",
    locationSource: "manual",
    authorId: "user-jun",
    place: "Tuileries Garden",
    address: "Pl. de la Concorde, 75001 Paris, France",
    lat: 48.8635,
    lng: 2.327,
    media: [
      {
        id: "media-paris-4",
        type: "photo",
        src: "https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=900&q=80",
        alt: "공원 의자와 노을",
        takenAt: "2026-04-12T17:03:00+02:00"
      }
    ],
    note: "걷다가 아무 말 없이 앉았는데, 그 침묵까지 여행의 일부처럼 느껴졌다."
  },
  {
    id: "memory-paris-4",
    tripId: "trip-paris-2026",
    capturedAt: "2026-04-13T11:35:00+02:00",
    createdAt: "2026-04-13T22:10:00+02:00",
    updatedAt: "2026-04-13T22:10:00+02:00",
    timeSource: "manual",
    locationSource: "manual",
    authorId: "user-me",
    place: "Louvre Museum",
    address: "Rue de Rivoli, 75001 Paris, France",
    lat: 48.8606,
    lng: 2.3376,
    media: [
      {
        id: "media-paris-5",
        type: "photo",
        src: "https://images.unsplash.com/photo-1565099824688-e93eb20fe622?auto=format&fit=crop&w=900&q=80",
        alt: "루브르 유리 피라미드",
        takenAt: "2026-04-13T11:31:00+02:00"
      }
    ],
    note: "밤에 숙소에서 뒤늦게 적었다. 그래도 이 순간은 점심 전의 밝은 공기와 함께 남겨두고 싶었다."
  },
  {
    id: "memory-paris-5",
    tripId: "trip-paris-2026",
    capturedAt: "2026-04-13T20:15:00+02:00",
    createdAt: "2026-04-13T20:22:00+02:00",
    updatedAt: "2026-04-13T20:22:00+02:00",
    timeSource: "current",
    locationSource: "manual",
    authorId: "user-mina",
    place: "Montmartre",
    address: "Montmartre, 75018 Paris, France",
    lat: 48.8867,
    lng: 2.3431,
    media: [
      {
        id: "media-paris-6",
        type: "photo",
        src: "https://images.unsplash.com/photo-1550340499-a6c60fc8287c?auto=format&fit=crop&w=900&q=80",
        alt: "몽마르트 언덕의 저녁",
        takenAt: "2026-04-13T20:13:00+02:00"
      }
    ],
    note: "도시가 천천히 어두워질 때, 하루가 끝나는 게 아쉬워서 더 오래 걸었다."
  },
  {
    id: "memory-tokyo-1",
    tripId: "trip-tokyo-2026",
    capturedAt: "2026-05-03T19:10:00+09:00",
    createdAt: "2026-05-03T19:15:00+09:00",
    updatedAt: "2026-05-03T19:15:00+09:00",
    timeSource: "current",
    locationSource: "manual",
    authorId: "user-me",
    place: "Shibuya Crossing",
    address: "Shibuya City, Tokyo 150-0043, Japan",
    lat: 35.6595,
    lng: 139.7005,
    media: [
      {
        id: "media-tokyo-1",
        type: "photo",
        src: "https://images.unsplash.com/photo-1542931287-023b922fa89b?auto=format&fit=crop&w=900&q=80",
        alt: "시부야 교차로의 밤",
        takenAt: "2026-05-03T19:07:00+09:00"
      }
    ],
    note: "사람들이 한꺼번에 흘러가는데 이상하게 우리만 천천히 걷는 느낌이었다."
  },
  {
    id: "memory-tokyo-2",
    tripId: "trip-tokyo-2026",
    capturedAt: "2026-05-04T12:40:00+09:00",
    createdAt: "2026-05-04T12:45:00+09:00",
    updatedAt: "2026-05-04T12:45:00+09:00",
    timeSource: "current",
    locationSource: "manual",
    authorId: "user-jun",
    place: "Ueno Park",
    address: "Uenokoen, Taito City, Tokyo 110-0007, Japan",
    lat: 35.7148,
    lng: 139.7731,
    media: [
      {
        id: "media-tokyo-2",
        type: "photo",
        src: "https://images.unsplash.com/photo-1526481280693-3bfa7568e0f3?auto=format&fit=crop&w=900&q=80",
        alt: "도쿄 공원의 산책길",
        takenAt: "2026-05-04T12:38:00+09:00"
      }
    ],
    note: "편의점에서 산 도시락을 공원 벤치에서 나눠 먹은 게 이상하게 제일 오래 기억날 것 같다."
  }
];
