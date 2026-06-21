import TripCard from "./TripCard.jsx";

export default function TripSelector({ trips, selectedTripId, onSelectTrip }) {
  return (
    <div className="trip-selector">
      {trips.map((trip) => (
        <TripCard
          key={trip.id}
          trip={trip}
          isSelected={trip.id === selectedTripId}
          onSelect={onSelectTrip}
        />
      ))}
    </div>
  );
}
