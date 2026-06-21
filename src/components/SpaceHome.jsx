import MemberAvatars from "./MemberAvatars.jsx";
import SpaceSwitcher from "./SpaceSwitcher.jsx";
import TripSelector from "./TripSelector.jsx";

export default function SpaceHome({
  space,
  trips,
  users,
  selectedTripId,
  onSelectTrip
}) {
  return (
    <section className="space-home">
      <SpaceSwitcher space={space} />

      <div className="space-hero">
        <img src={space.coverImage} alt="" />
        <div className="space-hero__content">
          <p className="eyebrow">{space.type} space</p>
          <h2>{space.name}</h2>
          <p>{space.description}</p>
          <MemberAvatars members={space.members} users={users} />
        </div>
      </div>

      <div className="section-heading">
        <p className="eyebrow">Trips</p>
        <h3>함께 꺼내볼 여행</h3>
      </div>
      <TripSelector
        trips={trips}
        selectedTripId={selectedTripId}
        onSelectTrip={onSelectTrip}
      />
    </section>
  );
}
