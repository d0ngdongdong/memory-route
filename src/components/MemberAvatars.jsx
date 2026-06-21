import { getUserById } from "../utils/travelData.js";

export default function MemberAvatars({ members, users }) {
  return (
    <div className="member-avatars" aria-label="Space members">
      {members.map((member) => {
        const user = getUserById(users, member.userId);

        return (
          <span
            className="member-avatar"
            key={member.userId}
            title={`${user?.name ?? "알 수 없음"} · ${member.role}`}
          >
            {user?.avatar ?? "?"}
          </span>
        );
      })}
    </div>
  );
}
