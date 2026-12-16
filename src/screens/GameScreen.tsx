import { useEffect, useMemo, useRef, useState } from 'react';
import {
  alivePlayers,
  getPrompt,
  submit,
  type GameState,
  type GameStore,
  type Input,
  type Prompt,
  type StepKind,
} from '../game/engine';
import { ROLES, type RoleId } from '../game/roles';
import { IconAdmin, IconBack, IconInfo } from '../components/Icons';
import { RoleInfoSheet } from '../components/RoleInfo';
import { AdminPanel } from '../components/AdminPanel';
import { useWakeLock } from '../useWakeLock';
import { Icon } from '../components/Icon';
import { Presence } from '../components/Presence';
import { haptic } from '../native/recorder';

const PICK_TITLE: Partial<Record<StepKind, string>> = {
  cupid: 'Wen hat Amor ausgewählt?',
  wildchild: 'Wer ist das Vorbild?',
  seer: 'Wen will die Seherin sehen?',
  fox: 'Auf wen zeigt der Fuchs?',
  guard: 'Wen beschützt der Heiler?',
  wolves: 'Wen haben die Werwölfe gewählt?',
  whitewolf: 'Wen tötet der Weiße Werwolf?',
  witch_poison: 'Wen vergiftet die Hexe?',
  captain_election: 'Wer wird Hauptmann?',
  vote: 'Wen hat das Dorf verurteilt?',
  hunter: 'Wen erschießt der Jäger?',
  successor: 'Wer wird neuer Hauptmann?',
};

type Stage = 'read' | 'pick' | 'confirm';

const STAGE_ORDER: Record<Stage, number> = { read: 0, pick: 1, confirm: 2 };

/* Merkt sich, ob der letzte Schrittwechsel vorwärts oder zurück ging (nur für die Einblend-Richtung).
   „step“ zählt Spielzustände, damit jeder Spielschritt neu einblendet. */
function useStepNav(state: GameState, past: number, stage: Stage) {
  const nav = useRef({ state, past, stage, step: 0, back: false, fromState: false });
  const p = nav.current;
  if (p.state !== state) {
    nav.current = { state, past, stage, step: p.step + 1, back: past < p.past, fromState: true };
  } else if (p.stage !== stage) {
    // Nach einem Spielschritt springt die Stufe per Effekt auf „read“ zurück – das gehört noch zum selben Wechsel.
    const back = p.fromState && stage === 'read' ? p.back : STAGE_ORDER[stage] < STAGE_ORDER[p.stage];
    nav.current = { ...p, stage, back, fromState: false };
  }
  return nav.current;
}

export function GameScreen({
  store,
  update,
  undo,
  onAbortRound,
}: {
  store: GameStore;
  update: (fn: (s: GameState) => GameState) => void;
  undo: () => void;
  onAbortRound: () => void;
}) {
  const state = store.state;
  const prompt = useMemo(() => getPrompt(state), [state]);
  const [stage, setStage] = useState<Stage>('read');
  const [sel, setSel] = useState<string[]>([]);
  const [paused, setPaused] = useState(false);
  const [help, setHelp] = useState(false);
  const [admin, setAdmin] = useState(false);
  useWakeLock(!paused);
  const nav = useStepNav(state, store.past.length, stage);

  useEffect(() => {
    setStage('read');
    setSel([]);
  }, [state]);

  const send = (input: Input) => update((s) => submit(s, input));
  const input = prompt.input;
  const isDay = state.phase === 'day';

  const back = () => {
    if (stage === 'confirm') setStage('pick');
    else if (stage === 'pick') setStage('read');
    else undo();
  };

  const rolesInGame = useMemo(() => {
    const set = new Set<RoleId>(state.players.filter((p) => !p.removed).map((p) => p.role));
    state.extraCards.forEach((r) => set.add(r));
    return [...set].sort((a, b) => Object.keys(ROLES).indexOf(a) - Object.keys(ROLES).indexOf(b));
  }, [state.players, state.extraCards]);

  return (
    <main className={`screen screen--game ${isDay ? 'screen--day' : 'screen--night'}`}>
      {/* Himmel: Nacht liegt unten, der Tag blendet darüber ein (Sonnenauf- und -untergang) */}
      <div className="game-sky screen--night" aria-hidden />
      <div className="game-sky game-sky--day screen--day" aria-hidden />
      <header className="topbar">
        <span className="topbar__spacer" />
        <div className="game__phase">
          <span className="game__phase-text rm-fade" key={`${isDay ? 'd' : 'n'}-${prompt.phaseLabel}`}>
            {isDay ? '☀️' : '🌙'} {prompt.phaseLabel}
          </span>
        </div>
        <button className="icon-btn" aria-label="Erzähler-Menü öffnen" onClick={() => setAdmin(true)}>
          <IconAdmin />
        </button>
      </header>
      <div className="progress" role="progressbar" aria-label="Fortschritt der Phase" aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(prompt.progress * 100)}>
        <div style={{ width: `${Math.max(4, prompt.progress * 100)}%` }} />
      </div>

      <div className={`game__body step-anim${nav.back ? ' step-anim--back' : ''}`} key={`${nav.step}-${stage}`}>
        {stage === 'read' && <ReadStage prompt={prompt} onNext={() => (input.type === 'players' ? setStage('pick') : send({ type: 'next' }))} onOption={(id) => send({ type: 'option', id })} />}
        {stage === 'pick' && input.type === 'players' && (
          <PickStage
            state={state}
            prompt={prompt}
            sel={sel}
            setSel={setSel}
            onDone={() => setStage('confirm')}
          />
        )}
        {stage === 'confirm' && input.type === 'players' && (
          <>
            <div className="hero hero--compact">
              <Icon className="hero__icon" name={prompt.icon} emoji={prompt.emoji} size={88} />
              <div className="hero__title">{prompt.title}</div>
            </div>
            <div className="confirm-card" role="status">
              <Icon className="confirm-card__icon" name="haken" emoji="✅" size={64} />
              <p>{input.confirm(sel)}</p>
            </div>
            <div className="action-area">
              <button
                className="btn btn--yellow btn--block"
                onClick={() => {
                  haptic('medium');
                  send({ type: 'players', ids: sel });
                }}
              >
                Bestätigen
              </button>
              <button className="btn btn--ghost btn--block btn--small" onClick={() => setStage('pick')}>
                Ändern
              </button>
            </div>
          </>
        )}
      </div>

      <nav className="bottombar" aria-label="Spielsteuerung">
        <button
          className="icon-btn"
          aria-label={stage === 'read' ? 'Schritt zurück' : 'Zurück'}
          onClick={back}
          disabled={stage === 'read' && store.past.length === 0}
          style={stage === 'read' && store.past.length === 0 ? { opacity: 0.35 } : undefined}
        >
          <IconBack />
        </button>
        <button className="coin-btn" aria-label="Pause" onClick={() => setPaused(true)}>
          <Icon name="pause" emoji="⏸️" size={84} />
        </button>
        <button className="icon-btn" aria-label="Rollenhilfe" onClick={() => setHelp(true)}>
          <IconInfo />
        </button>
      </nav>

      <Presence>
        {paused && (
          <div className="pause" role="dialog" aria-modal="true" aria-label="Pause">
            <Icon name="sanduhr" emoji="⏸️" size={96} />
            <h2>Pause</h2>
            <p style={{ margin: 0, opacity: 0.8 }}>Der Spielstand ist gespeichert.</p>
            <button className="coin-btn" aria-label="Weiterspielen" onClick={() => setPaused(false)}>
              <Icon name="play" emoji="▶️" size={96} />
            </button>
          </div>
        )}
      </Presence>
      <Presence>
        {help && <RoleInfoSheet roles={rolesInGame} onClose={() => setHelp(false)} captain={state.settings.captainElection} />}
      </Presence>
      <Presence>
        {admin && (
          <AdminPanel
            store={store}
            update={update}
            undo={undo}
            onClose={() => setAdmin(false)}
            onAbortRound={onAbortRound}
          />
        )}
      </Presence>
    </main>
  );
}

function ReadStage({ prompt, onNext, onOption }: { prompt: Prompt; onNext: () => void; onOption: (id: string) => void }) {
  const input = prompt.input;
  const [sleep, ...rest] = prompt.read.split('\n\n');
  const hasSleep = rest.length > 0 && /schließ/.test(sleep);
  const paragraphs = hasSleep ? rest : prompt.read ? [prompt.read] : [];
  return (
    <>
      <div className={`hero${prompt.big || prompt.read.length > 150 ? ' hero--compact' : ''}`}>
        <Icon className="hero__icon" name={prompt.icon} emoji={prompt.emoji} size={180} />
        <h1 className="hero__title">{prompt.title}</h1>
        {prompt.big && (
          <div className="big-result" role="status">
            <Icon className="big-result__icon" name={prompt.big.icon} emoji={prompt.big.emoji} size={72} />
            <div className="big-result__label">{prompt.big.label}</div>
          </div>
        )}
      </div>
      {prompt.hint && (
        <div className="narrator-note">
          <span className="narrator-note__tag">Nur für dich</span>
          <span>{prompt.hint}</span>
        </div>
      )}
      {(paragraphs.length > 0 || hasSleep) && (
        <div className="readbox">
          <div className="readbox__tag">📣 Vorlesen</div>
          {hasSleep && <p className="readbox__sleep">{sleep}</p>}
          {paragraphs.map((t, i) => (
            <p key={i}>{t}</p>
          ))}
        </div>
      )}
      <div className="action-area">
        {input.type === 'options' ? (
          <div className="options">
            {input.options.map((o) => (
              <button
                key={o.id}
                className={`option-btn${o.primary ? '' : ' option-btn--primary'}`}
                onClick={() => onOption(o.id)}
              >
                <Icon className="option-btn__icon" name={o.icon} emoji={o.emoji} size={36} />
                {o.label}
              </button>
            ))}
          </div>
        ) : prompt.kind === 'game_over' ? null : (
          <button className="btn btn--yellow btn--block" onClick={onNext}>
            {input.type === 'players' ? 'Auswahl treffen' : 'Weiter'}
          </button>
        )}
      </div>
    </>
  );
}

function PickStage({
  state,
  prompt,
  sel,
  setSel,
  onDone,
}: {
  state: GameState;
  prompt: Prompt;
  sel: string[];
  setSel: (ids: string[]) => void;
  onDone: () => void;
}) {
  const [noneChosen, setNoneChosen] = useState(false);
  const input = prompt.input;
  if (input.type !== 'players') return null;
  const cands = new Set(input.candidates);
  const alive = alivePlayers(state);

  const toggle = (id: string) => {
    setNoneChosen(false);
    if (sel.includes(id)) setSel(sel.filter((x) => x !== id));
    else if (input.max === 1) setSel([id]);
    else if (sel.length < input.max) setSel([...sel, id]);
    else return;
    haptic('selection');
  };

  const valid = (noneChosen && !!input.noneLabel) || (sel.length >= input.min && sel.length <= input.max);
  const need = input.min === input.max ? input.min : null;

  return (
    <>
      <div className="grid-head">
        <h2>
          <Icon className="grid-head__icon" name={prompt.icon} emoji={prompt.emoji} size={40} />
          {PICK_TITLE[prompt.kind] ?? prompt.title}
        </h2>
        <p>{need && need > 1 ? `Tippe ${need} Spieler an (${sel.length}/${need}).` : 'Tippe den Spieler an, auf den gezeigt wurde.'}</p>
      </div>
      <div className="scroll">
        <div className="player-grid" role="group" aria-label="Lebende Spieler">
          {alive.map((p) => {
            const selected = sel.includes(p.id);
            return (
              <button
                key={p.id}
                className={`pcell${selected ? ' pcell--selected' : ''}`}
                aria-pressed={selected}
                disabled={!cands.has(p.id)}
                onClick={() => toggle(p.id)}
              >
                {state.captain === p.id && (
                  <span className="pcell__badge" aria-label="Hauptmann">
                    🎖️
                  </span>
                )}
                <span className="pcell__avatar" aria-hidden>
                  {p.name.slice(0, 1).toUpperCase()}
                </span>
                {p.name}
              </button>
            );
          })}
          {input.noneLabel && (
            <button
              className={`pcell pcell--none${noneChosen ? ' pcell--selected' : ''}`}
              aria-pressed={noneChosen}
              onClick={() => {
                haptic('selection');
                setNoneChosen(!noneChosen);
                setSel([]);
              }}
            >
              <Icon className="pcell__none-icon" name="verbot" emoji="🚫" size={32} /> {input.noneLabel}
            </button>
          )}
        </div>
      </div>
      <div className="action-area">
        <button className="btn btn--yellow btn--block" disabled={!valid} onClick={onDone}>
          Weiter
        </button>
      </div>
    </>
  );
}

