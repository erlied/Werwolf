import { useEffect, useRef, useState, type FormEvent } from 'react';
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
import { OrderSheet } from '../components/OrderSheet';
import { RoleInfoSheet } from '../components/RoleInfo';
import { Icon } from '../components/Icon';
import { Presence, LEAVE_MS } from '../components/Presence';
import { haptic } from '../native/recorder';

/**
 * Zahl, die beim Wechsel rollt: größer → alte Zahl gleitet nach oben hinaus, neue
 * kommt von unten; kleiner → umgekehrt. Beim ersten Anzeigen bewegt sich nichts.
 */
export function RollNumber({ value }: { value: number }) {
  const [s, setS] = useState({ shown: value, prev: null as number | null, dir: 'up' as 'up' | 'down', n: 0 });
  if (value !== s.shown) setS({ shown: value, prev: s.shown, dir: value > s.shown ? 'up' : 'down', n: s.n + 1 });

  // Alte Zahl nach dem Hinausrollen entfernen
  useEffect(() => {
    if (s.prev === null) return;
    const n = s.n;
    const t = window.setTimeout(() => setS((c) => (c.n === n ? { ...c, prev: null } : c)), 280);
    return () => window.clearTimeout(t);
  }, [s.n, s.prev]);

  return (
    <span className="roll">
      {s.prev !== null && (
        <span key={`o${s.n}`} className={`roll__out roll--${s.dir}`} aria-hidden>
          {s.prev}
        </span>
      )}
      <span key={`i${s.n}`} className={s.n ? `roll__in roll--${s.dir}` : undefined}>
        {s.shown}
      </span>
    </span>
  );
}

function PlayerRow({
  p,
  index,
  isNew,
  onToggle,
  onDelete,
}: {
  p: RosterPlayer;
  index: number;
  isNew: boolean;
  onToggle: () => void;
  onDelete: () => void;
}) {
  const { attributes, listeners, setNodeRef, setActivatorNodeRef, transform, transition, isDragging } = useSortable({
    id: p.id,
    // Nachbarn weichen mit leichter Feder aus, die losgelassene Zeile setzt sich federnd
    transition: { duration: 300, easing: 'var(--snappy)' },
  });
  return (
    <div
      ref={setNodeRef}
      className={`player-row${isDragging ? ' player-row--dragging' : ''}${p.active ? '' : ' player-row--inactive'}${
        isNew ? ' player-row--new' : ''
      }`}
      style={{
        transform: CSS.Translate.toString(transform),
        // Anheben/Absetzen (scale, Schatten) läuft über eigene Übergänge in motion-setup.css
        transition: [transition, 'scale var(--dur) var(--spring)', 'box-shadow var(--dur) var(--ease)']
          .filter(Boolean)
          .join(', '),
      }}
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
        onClick={() => {
          haptic('selection');
          onToggle();
        }}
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
  const [ordering, setOrdering] = useState(false);
  const [info, setInfo] = useState<RoleId | null>(null);
  const sensors = useSensors(
    useSensor(PointerSensor),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  );
  const v = validateSetup(roster);

  // Zeilen, die schon beim Öffnen da waren, erscheinen ohne Animation
  const [initialIds] = useState(() => new Set(roster.players.map((p) => p.id)));
  // Gelöschte Zeile klappt noch kurz zusammen, bevor sie verschwindet
  const [leaving, setLeaving] = useState<{ p: RosterPlayer; index: number } | null>(null);
  useEffect(() => {
    if (!leaving) return;
    const t = window.setTimeout(() => setLeaving(null), LEAVE_MS);
    return () => window.clearTimeout(t);
  }, [leaving]);

  // Rollenzahlen, die sich ohne Tippen auf genau diesen Zähler ändern (automatische
  // Anpassung, Vorschlag, Dieb), kurz aufleuchten lassen
  const tapped = useRef<RoleId | null>(null);
  const prevRoles = useRef(roster.roles);
  const [flash, setFlash] = useState<{ ids: RoleId[]; n: number }>({ ids: [], n: 0 });
  useEffect(() => {
    const before = prevRoles.current;
    prevRoles.current = roster.roles;
    const own = tapped.current;
    tapped.current = null;
    if (before === roster.roles) return;
    const ids = ROLE_LIST.map((r) => r.id).filter(
      (id) => id !== own && (before[id] ?? 0) !== (roster.roles[id] ?? 0) && (roster.roles[id] ?? 0) > 0,
    );
    if (ids.length) setFlash((f) => ({ ids, n: f.n + 1 }));
  }, [roster.roles]);
  useEffect(() => {
    if (!flash.ids.length) return;
    const n = flash.n;
    const t = window.setTimeout(() => setFlash((f) => (f.n === n ? { ...f, ids: [] } : f)), 700);
    return () => window.clearTimeout(t);
  }, [flash]);

  const addName = (e: FormEvent) => {
    e.preventDefault();
    const n = name.trim();
    if (!n) return;
    setRoster({ ...roster, players: [...roster.players, { id: newId(), name: n, active: true }] });
    setName('');
  };

  const onDragStart = () => haptic('light');

  const onDragEnd = (e: DragEndEvent) => {
    const { active, over } = e;
    if (!over || active.id === over.id) return;
    const from = roster.players.findIndex((p) => p.id === active.id);
    const to = roster.players.findIndex((p) => p.id === over.id);
    setRoster({ ...roster, players: arrayMove(roster.players, from, to) });
  };

  const setCount = (id: RoleId, n: number) => {
    tapped.current = id;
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
        {v.playerCount > 1 && (
          <button
            className="btn btn--small btn--ghost btn--block"
            style={{ marginBottom: 12 }}
            onClick={() => setOrdering(true)}
          >
            Reihenfolge antippen
          </button>
        )}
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
          <DndContext
            sensors={sensors}
            collisionDetection={closestCenter}
            onDragStart={onDragStart}
            onDragEnd={onDragEnd}
            modifiers={[restrictToVerticalAxis]}
          >
            <SortableContext items={roster.players.map((p) => p.id)} strategy={verticalListSortingStrategy}>
              {withLeaving(roster.players, leaving).map((p) =>
                'leaving' in p ? (
                  <div key={`leaving-${p.id}`} className="player-row player-row--leaving" aria-hidden>
                    <span className="drag-handle" />
                    <span className="player-row__num" />
                    <span className="player-row__name">{p.name}</span>
                  </div>
                ) : (
                  <PlayerRow
                    key={p.id}
                    p={p}
                    index={p.active ? ++seat : 0}
                    isNew={!initialIds.has(p.id)}
                    onToggle={() =>
                      setRoster({
                        ...roster,
                        players: roster.players.map((x) => (x.id === p.id ? { ...x, active: !x.active } : x)),
                      })
                    }
                    onDelete={() => setDeleteId(p.id)}
                  />
                ),
              )}
            </SortableContext>
          </DndContext>
        </div>
        <p className="hint-text">
          Die Reihenfolge ist die Sitzreihenfolge im Kreis (im Uhrzeigersinn). Zum Ändern am Griff ☰ ziehen oder
          alle der Reihe nach antippen.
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
                    {flash.ids.includes(r.id) && <span key={flash.n} className="counter__flash" aria-hidden />}
                    <RollNumber value={n} />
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
        {ordering && <OrderSheet roster={roster} setRoster={setRoster} onClose={() => setOrdering(false)} />}
      </Presence>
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
              const at = roster.players.findIndex((p) => p.id === deleteId);
              if (at >= 0) setLeaving({ p: roster.players[at], index: at });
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

/** Spielerliste plus der gerade gelöschten Zeile an ihrer alten Stelle */
function withLeaving(
  players: RosterPlayer[],
  leaving: { p: RosterPlayer; index: number } | null,
): (RosterPlayer | (RosterPlayer & { leaving: true }))[] {
  if (!leaving || players.some((p) => p.id === leaving.p.id)) return players;
  const list: (RosterPlayer | (RosterPlayer & { leaving: true }))[] = [...players];
  list.splice(Math.min(leaving.index, list.length), 0, { ...leaving.p, leaving: true });
  return list;
}
