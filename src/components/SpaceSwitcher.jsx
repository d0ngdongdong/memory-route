export default function SpaceSwitcher({ space }) {
  return (
    <div className="space-switcher" aria-label="현재 Space">
      <span className="space-switcher__dot" />
      <div>
        <p>Current Space</p>
        <strong>{space.name}</strong>
      </div>
    </div>
  );
}
