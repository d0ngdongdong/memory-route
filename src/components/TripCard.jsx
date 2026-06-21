import { formatDateRange } from "../utils/travelData.js";

export default function TripCard({ trip, isSelected, onSelect }) {
  return (
    <button
      type="button"
      className={`trip-card ${isSelected ? "trip-card--selected" : ""}`}
      onClick={() => onSelect(trip.id)}
    >
      <img src={trip.coverImage} alt="" />
      <span>{formatDateRange(trip.startDate, trip.endDate)}</span>
      <strong>{trip.title}</strong>
      <small>{trip.location}</small>
    </button>
  );
}
