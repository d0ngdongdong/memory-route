import { useState } from "react";

export default function UserRegistrationForm({ users, currentUserId, onSelectUser, onAddUser }) {
  const [name, setName] = useState("");
  const [role, setRole] = useState("editor");

  function handleSubmit(event) {
    event.preventDefault();
    if (!name.trim()) return;
    onAddUser({ name, role });
    setName("");
    setRole("editor");
  }

  return (
    <section className="form-card">
      <div className="section-heading">
        <p className="eyebrow">People</p>
        <h3>함께 기록할 사람</h3>
      </div>

      <div className="user-list">
        {users.map((user) => (
          <button
            type="button"
            className={`user-chip ${user.id === currentUserId ? "is-active" : ""}`}
            key={user.id}
            onClick={() => onSelectUser(user.id)}
          >
            <span>{user.avatar}</span>
            {user.name}
          </button>
        ))}
      </div>

      <form className="stack-form" onSubmit={handleSubmit}>
        <label>
          이름
          <input
            value={name}
            onChange={(event) => setName(event.target.value)}
            placeholder="예: 수진"
          />
        </label>
        <label>
          역할
          <select value={role} onChange={(event) => setRole(event.target.value)}>
            <option value="editor">editor</option>
            <option value="viewer">viewer</option>
            <option value="owner">owner</option>
          </select>
        </label>
        <button type="submit" className="primary-button">
          User 추가하기
        </button>
      </form>
    </section>
  );
}
