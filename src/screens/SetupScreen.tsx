import { useState, type FormEvent } from 'react';
import {
  DndContext,
  KeyboardSensor,
  PointerSensor,
  closestCenter,
  useSensor,
  useSensors,
  type DragEndEvent,
} from '@dnd-kit/core';
import {
  SortableContext,
  arrayMove,
  sortableKeyboardCoordinates,
  useSortable,
  verticalListSortingStrategy,
} from '@dnd-kit/sortable';
import { restrictToVerticalAxis } from '../dnd';
import { CSS } from '@dnd-kit/utilities';
import { ROLE_LIST, ROLES, suggestRoles, type RoleId } from '../game/roles';
import { newId, type Roster, type RosterPlayer } from '../storage';
import { validateSetup } from '../setup';
import { IconBack, IconGrip, IconTrash } from '../components/Icons';
import { Dialog } from '../components/Sheet';
import { RoleInfoSheet } from '../components/RoleInfo';
import { Icon } from '../components/Icon';
import { Presence } from '../components/Presence';

function PlayerRow({
  p,
  index,
  onToggle,
  onDelete,
}: {
  p: RosterPlayer;
  index: number;
  onToggle: () => void;
  onDelete: () => void;
}) {
  const { attributes, listeners, setNodeRef, setActivatorNodeRef, transform, transition, isDragging } = useSortable({
    id: p.id,
  });
  return (
    <div
      ref={setNodeRef}
      className={`player-row${isDragging ? ' player-row--dragging' : ''}${p.active ? '' : ' player-row--inactive'}`}
      style={{ transform: CSS.Transform.toString(transform), transition }}
    >
      <button
        ref={setActivatorNodeRef}
        className="drag-handle"
        aria-label={`${p.name} verschieben`}
        {...attributes}
        {...listeners}
      >
        <IconGrip />
      </button>
      <span className="player-row__num">{p.active ? index : '–'}</span>
      <span className="player-row__name">{p.name}</span>
      <button
        className="switch-hit"
        role="switch"
        aria-checked={p.active}
        aria-label={`${p.name} ${p.active ? 'spielt mit' : 'setzt aus'}`}
        onClick={onToggle}
      >
        <span className="switch" aria-checked={p.active} />
        <span className="mini-label">{p.active ? 'spielt mit' : 'setzt aus'}</span>
      </button>
      <button className="icon-btn" style={{ background: 'transparent' }} aria-label={`${p.name} löschen`} onClick={onDelete}>
        <IconTrash />
      </button>
    </div>
  );
}

export function SetupScreen({
  roster,
  setRoster,
  onBack,
  onStart,
}: {
  roster: Roster;
  setRoster: (r: Roster) => void;
  onBack: () => void;
  onStart: () => void;
}) {
  const [name, setName] = useState('');
  const [confirmClear, setConfirmClear] = useState(false);
  const [deleteId, setDeleteId] = useState<string | null>(null);
  const [info, setInfo] = useState<RoleId | null>(null);
  const sensors = useSensors(
    useSensor(PointerSensor),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  );
  const v = validateSetup(roster);

  const addName = (e: FormEvent) => {
    e.preventDefault();
    const n = name.trim();
    if (!n) return;
    setRoster({ ...roster, players: [...roster.players, { id: newId(), name: n, active: true }] });
    setName('');
  };

  const onDragEnd = (e: DragEndEvent) => {
    const { active, over } = e;
    if (!over || active.id === over.id) return;
    const from = roster.players.findIndex((p) => p.id === active.id);
    const to = roster.players.findIndex((p) => p.id === over.id);
    setRoster({ ...roster, players: arrayMove(roster.players, from, to) });
  };

  const setCount = (id: RoleId, n: number) => {
    const max = ROLES[id].single ? 1 : 40;
    const before = roster.roles[id] ?? 0;
    const roles = { ...roster.roles, [id]: Math.max(0, Math.min(max, n)) };
    // Anleitung: Mit dem Dieb kommen zwei zusätzliche Dorfbewohner-Karten ins Spiel
    if (id === 'dieb' && before === 0 && roles.dieb === 1) roles.dorfbewohner = (roles.dorfbewohner ?? 0) + 2;
    if (id === 'dieb' && before === 1 && !roles.dieb) roles.dorfbewohner = Math.max(0, (roles.dorfbewohner ?? 0) - 2);
    for (const k of Object.keys(roles) as RoleId[]) if (!roles[k]) delete roles[k];
    setRoster({ ...roster, roles, roleBase: roles });
  };

  const activeRoles = ROLE_LIST.filter((r) => (roster.roles[r.id] ?? 0) > 0);
  const otherRoles = ROLE_LIST.filter((r) => !(roster.roles[r.id] ?? 0));
  let seat = 0;

  const suggest = () => {
    const roles = suggestRoles(v.playerCount);
    setRoster({ ...roster, roles, roleBase: roles });
  };

  return (
    <main className="screen screen--petrol">
      <header className="topbar">
        <button className="icon-btn" aria-label="Zurück" onClick={onBack}>
          <IconBack />
        </button>
        <h1>Spieler &amp; Rollen</h1>
        <span className="topbar__spacer" />
      </header>

      <div className="scroll">
        <div className={`warn${v.ok ? ' warn--ok' : ''}`} role="status" aria-live="polite">
          <span aria-hidden>{v.ok ? '✅' : '⚠️'}</span>
          <span>{v.message}</span>
        </div>

        <h2 className="section-title">Spieler ({v.playerCount})</h2>
        <div className="group">
          <form className="add-row" onSubmit={addName}>
            <input
              className="text-input"
              value={name}
              onChange={(e) => setName(e.target.value)}
              placeholder="Name eingeben"
              aria-label="Neuer Spielername"
              autoCapitalize="words"
              autoComplete="off"
              enterKeyHint="done"
              maxLength={24}
            />
            <button className="btn btn--small btn--yellow" type="submit" disabled={!name.trim()}>
              Hinzufügen
            </button>
          </form>
          <DndContext sensors={sensors} collisionDetection={closestCenter} onDragEnd={onDragEnd} modifiers={[restrictToVerticalAxis]}>
            <SortableContext items={roster.players.map((p) => p.id)} strategy={verticalListSortingStrategy}>
              {roster.players.map((p) => (
                <PlayerRow
                  key={p.id}
                  p={p}
                  index={p.active ? ++seat : 0}
                  onToggle={() =>
                    setRoster({
                      ...roster,
                      players: roster.players.map((x) => (x.id === p.id ? { ...x, active: !x.active } : x)),
                    })
                  }
                  onDelete={() => setDeleteId(p.id)}
                />
              ))}
            </SortableContext>
          </DndContext>
        </div>
        <p className="hint-text">
          Die Reihenfolge ist die Sitzreihenfolge im Kreis (im Uhrzeigersinn). Zum Ändern am Griff ☰ ziehen.
        </p>
        {roster.players.length > 0 && (
          <button className="btn btn--small btn--ghost" style={{ marginTop: 12 }} onClick={() => setConfirmClear(true)}>
            Alle Namen löschen
          </button>
        )}

        <h2 className="section-title">Aktive Rollen ({v.cardCount})</h2>
        <div className="group">
          {activeRoles.length === 0 && <div className="row">Noch keine Rollen gewählt.</div>}
          {activeRoles.map((r) => {
            const n = roster.roles[r.id] ?? 0;
            return (
              <div className="row row--role" key={r.id}>
                <Icon className="row__icon" name={r.id} emoji={r.emoji} size={44} />
                <span className="row__label">{r.name}</span>
                <button className="info-btn" aria-label={`Info zu ${r.name}`} onClick={() => setInfo(r.id)}>
                  <span>i</span>
                </button>
                <div className="counter">
                  <button className="counter__btn" aria-label={`${r.name} weniger`} onClick={() => setCount(r.id, n - 1)}>
                    −
                  </button>
                  <span className="counter__num" aria-live="polite">
                    {n}
                  </span>
                  {!r.single ? (
                    <button className="counter__btn" aria-label={`${r.name} mehr`} onClick={() => setCount(r.id, n + 1)}>
                      +
                    </button>
                  ) : (
                    <span className="counter__max" title="Diese Rolle gibt es nur einmal">
                      max. 1
                    </span>
                  )}
                </div>
              </div>
            );
          })}
        </div>
        <button className="btn btn--small btn--ghost" style={{ marginTop: 12 }} onClick={suggest} disabled={v.playerCount < 4}>
          Vorschlag für {v.playerCount} Spieler
        </button>
        <p className="hint-text">
          Ändert sich die Zahl der Mitspieler, passen sich die Rollen automatisch an: Sonderrollen bleiben, Werwölfe und
          Dorfbewohner werden angepasst.
        </p>

        <h2 className="section-title">Andere Rollen</h2>
        <div className="group" style={{ marginBottom: 16 }}>
          {otherRoles.map((r) => (
            <div className="row row--role" key={r.id}>
              <Icon className="row__icon" name={r.id} emoji={r.emoji} size={44} />
              <span className="row__label">
                {r.name}
                {r.expansion && <span className="mini-label" style={{ display: 'block', textAlign: 'left' }}>Extra</span>}
              </span>
              <button className="info-btn" aria-label={`Info zu ${r.name}`} onClick={() => setInfo(r.id)}>
                <span>i</span>
              </button>
              <button
                className="counter__btn counter__btn--plus"
                aria-label={`${r.name} hinzufügen`}
                onClick={() => setCount(r.id, 1)}
              >
                +
              </button>
            </div>
          ))}
        </div>
      </div>

      <div className="footer">
        <button className="btn btn--yellow btn--block" onClick={onStart} disabled={!v.ok}>
          Spiel starten
        </button>
      </div>

      <Presence>
        {info && <RoleInfoSheet roles={[info]} title={ROLES[info].name} onClose={() => setInfo(null)} />}
      </Presence>
      <Presence>
        {confirmClear && (
          <Dialog
            title="Alle Namen löschen?"
            text="Die gespeicherte Spielerliste wird komplett geleert. Das kann nicht rückgängig gemacht werden."
            confirmLabel="Alle löschen"
            danger
            onConfirm={() => {
              setRoster({ ...roster, players: [] });
              setConfirmClear(false);
            }}
            onCancel={() => setConfirmClear(false)}
          />
        )}
      </Presence>
      <Presence>
        {deleteId && (
          <Dialog
            title={`${roster.players.find((p) => p.id === deleteId)?.name ?? ''} löschen?`}
            text="Der Name wird aus der gespeicherten Liste entfernt. Zum Aussetzen für eine Runde lieber den Schalter benutzen."
            confirmLabel="Löschen"
            danger
            onConfirm={() => {
              setRoster({ ...roster, players: roster.players.filter((p) => p.id !== deleteId) });
              setDeleteId(null);
            }}
            onCancel={() => setDeleteId(null)}
          />
        )}
      </Presence>
    </main>
  );
}
