export default function RoutePolyline({ points }) {
  if (points.length < 2) return null;

  const linePoints = points.map((point) => `${point.x},${point.y}`).join(" ");

  return (
    <svg className="fallback-route" viewBox="0 0 100 100" preserveAspectRatio="none">
      <polyline points={linePoints} fill="none" vectorEffect="non-scaling-stroke" />
    </svg>
  );
}
