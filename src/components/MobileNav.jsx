const tabs = [
  { id: "home", label: "Home" },
  { id: "timeline", label: "Timeline" },
  { id: "map", label: "Map" },
  { id: "add", label: "Add" },
  { id: "people", label: "People" }
];

export default function MobileNav({ activeTab, onChange }) {
  return (
    <nav className="mobile-nav" aria-label="앱 내비게이션">
      {tabs.map((tab) => (
        <button
          type="button"
          key={tab.id}
          className={activeTab === tab.id ? "is-active" : ""}
          onClick={() => onChange(tab.id)}
        >
          {tab.label}
        </button>
      ))}
    </nav>
  );
}
