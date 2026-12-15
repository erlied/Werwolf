import { HAUPTMANN_INFO, ROLES, TEAM_LABEL, type RoleId } from '../game/roles';
import { Sheet } from './Sheet';
import { Icon } from './Icon';

export function RoleInfoItem({ id }: { id: RoleId }) {
  const r = ROLES[id];
  return (
    <div className="role-info">
      <Icon className="role-info__icon" name={r.id} emoji={r.emoji} size={56} />
      <div>
        <h3>{r.name}</h3>
        <div className="role-info__team">Team: {TEAM_LABEL[r.team]}</div>
        <p>{r.description}</p>
      </div>
    </div>
  );
}

export function RoleInfoSheet({
  roles,
  onClose,
  title = 'Rollenhilfe',
  captain,
}: {
  roles: RoleId[];
  onClose: () => void;
  title?: string;
  captain?: boolean;
}) {
  return (
    <Sheet title={title} onClose={onClose}>
      {roles.map((id) => (
        <RoleInfoItem key={id} id={id} />
      ))}
      {captain && (
        <div className="role-info">
          <Icon className="role-info__icon" name="hauptmann" emoji={HAUPTMANN_INFO.emoji} size={56} />
          <div>
            <h3>{HAUPTMANN_INFO.name}</h3>
            <div className="role-info__team">Titel, keine Karte</div>
            <p>{HAUPTMANN_INFO.description}</p>
          </div>
        </div>
      )}
    </Sheet>
  );
}
