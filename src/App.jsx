import { useEffect, useMemo, useState } from "react";
import AddMemoryForm from "./components/AddMemoryForm.jsx";
import AddTripForm from "./components/AddTripForm.jsx";
import IntroSection from "./components/IntroSection.jsx";
import MobileNav from "./components/MobileNav.jsx";
import SpaceHome from "./components/SpaceHome.jsx";
import TravelViewer from "./components/TravelViewer.jsx";
import UserRegistrationForm from "./components/UserRegistrationForm.jsx";
import useLocalStorageState from "./hooks/useLocalStorageState.js";
import { memories, spaces, trips, users } from "./data/mockData.js";
import { createMemory, createTrip, createUser } from "./utils/createRecords.js";
import { getMemoriesForTrip, getTripsForSpace } from "./utils/travelData.js";

const initialData = { users, spaces, trips, memories };

export default function App() {
  const [hasEntered, setHasEntered] = useState(false);
  const [activeTab, setActiveTab] = useState("home");
  const [appData, setAppData] = useLocalStorageState("memory-route-data", initialData);
  const [currentUserId, setCurrentUserId] = useLocalStorageState(
    "memory-route-current-user",
    appData.users[0]?.id
  );
  const [selectedSpaceId] = useState(appData.spaces[0]?.id);
  const selectedSpace = appData.spaces.find((space) => space.id === selectedSpaceId);
  const spaceTrips = useMemo(
    () => getTripsForSpace(appData.trips, selectedSpaceId),
    [appData.trips, selectedSpaceId]
  );
  const [selectedTripId, setSelectedTripId] = useState(spaceTrips[0]?.id);
  const selectedTrip = spaceTrips.find((trip) => trip.id === selectedTripId);
  const tripMemories = useMemo(
    () => getMemoriesForTrip(appData.memories, selectedTripId),
    [appData.memories, selectedTripId]
  );
  const currentUser =
    appData.users.find((user) => user.id === currentUserId) ?? appData.users[0];

  useEffect(() => {
    if (!selectedTripId && spaceTrips[0]) {
      setSelectedTripId(spaceTrips[0].id);
      return;
    }

    if (selectedTripId && !spaceTrips.some((trip) => trip.id === selectedTripId)) {
      setSelectedTripId(spaceTrips[0]?.id);
    }
  }, [selectedTripId, spaceTrips]);

  function handleAddUser(form) {
    const { user, role } = createUser(form);
    setAppData((current) => ({
      ...current,
      users: [...current.users, user],
      spaces: current.spaces.map((space) =>
        space.id === selectedSpaceId
          ? {
              ...space,
              members: [...space.members, { userId: user.id, role }]
            }
          : space
      )
    }));
    setCurrentUserId(user.id);
  }

  function handleAddTrip(form) {
    const trip = createTrip(selectedSpaceId, form);
    setAppData((current) => ({
      ...current,
      trips: [...current.trips, trip]
    }));
    setSelectedTripId(trip.id);
    setActiveTab("timeline");
  }

  function handleAddMemory(form) {
    const memory = createMemory(selectedTripId, currentUser.id, form);
    setAppData((current) => ({
      ...current,
      memories: [...current.memories, memory]
    }));
    setActiveTab("timeline");
  }

  if (!hasEntered) {
    return (
      <IntroSection
        coverImage={selectedSpace.coverImage}
        onStart={() => setHasEntered(true)}
      />
    );
  }

  return (
    <main className="app-shell">
      <header className="mobile-app-header">
        <div>
          <p className="eyebrow">Memory Route</p>
          <h1>{selectedSpace.name}</h1>
        </div>
        <button type="button" className="user-badge" onClick={() => setActiveTab("people")}>
          {currentUser.avatar}
        </button>
      </header>

      {activeTab === "home" && (
        <SpaceHome
          space={selectedSpace}
          trips={spaceTrips}
          users={appData.users}
          selectedTripId={selectedTripId}
          onSelectTrip={(tripId) => {
            setSelectedTripId(tripId);
            setActiveTab("timeline");
          }}
        />
      )}

      {(activeTab === "timeline" || activeTab === "map") &&
        (selectedTrip ? (
          <TravelViewer
            trip={selectedTrip}
            memories={tripMemories}
            users={appData.users}
            viewMode={activeTab === "map" ? "map" : "timeline"}
            onViewModeChange={(mode) => setActiveTab(mode === "map" ? "map" : "timeline")}
          />
        ) : (
          <section className="empty-panel">
            <p>아직 이 Space에 담긴 여행이 없어요.</p>
            <span>Add 탭에서 첫 Trip을 만들면 Timeline과 Map Route가 표시됩니다.</span>
          </section>
        ))}

      {activeTab === "add" && (
        <div className="create-stack">
          {selectedTrip && currentUser && (
            <AddMemoryForm
              trip={selectedTrip}
              currentUser={currentUser}
              onAddMemory={handleAddMemory}
            />
          )}
          <AddTripForm onAddTrip={handleAddTrip} />
        </div>
      )}

      {activeTab === "people" && (
        <UserRegistrationForm
          users={appData.users}
          currentUserId={currentUser.id}
          onSelectUser={setCurrentUserId}
          onAddUser={handleAddUser}
        />
      )}

      <MobileNav activeTab={activeTab} onChange={setActiveTab} />
    </main>
  );
}
