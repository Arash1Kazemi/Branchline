import { useEffect, useRef, useState, type ReactNode } from 'react';
import { Check, ChevronDown, Copy, GitBranch, Tag, X } from 'lucide-react';
import type { Ref } from './data';

export function Avatar({ name }: { name: string }) {
  const key = name.toLowerCase().split(' ')[0];
  const [bg, hair, skin, shirt] = (
    {
      alice: ['#ffd8b5', '#723c31', '#ffbd88', '#ca5141'],
      carol: ['#d7caff', '#302b46', '#ffd4af', '#6951bf'],
      bob: ['#b8e3ff', '#a25836', '#ffcea7', '#2877b7'],
      dave: ['#b4ece2', '#36272d', '#b87552', '#177868'],
      erin: ['#ffcfe3', '#ab5225', '#ffdbb3', '#ae427a'],
    } as Record<string, string[]>
  )[key] || ['#d4e4ff', '#414958', '#e9a87d', '#516889'];
  const long = ['alice', 'carol', 'erin'].includes(key);
  return (
    <svg viewBox="0 0 16 16" shapeRendering="crispEdges" aria-hidden className="avatar">
      <path fill={bg} d="M0 0h16v16H0z" />
      <path fill={hair} d={long ? 'M5 2h6v1h2v3h1v7H2V6h1V3h2z' : 'M4 3h1V2h6v1h2v6H3V4h1z'} />
      <path fill={shirt} d="M5 12h6v1h2v1h1v2H2v-2h1v-1h2z" />
      <path fill={skin} d="M5 5h6v1h1v2h1v2h-1v1h-2v1H9v1H7v-1H6v-1H4v-1H3V8h1V6h1z" />
      <path fill={hair} d={long ? 'M4 4h7v1H8v1H6v1H4zM10 5h2v2h-1V6h-1z' : 'M4 4h8v2h-2V5H8v1H4z'} />
      <path fill="#292636" d="M5 7h1v2H5zm5 0h1v2h-1zM7 10h2v1H7z" />
      {key === 'dave' && <path fill={hair} d="M4 9h1v1h1v1h4v-1h1V9h1v3h-2v1H6v-1H4z" />}
      {key === 'carol' && <path fill="#ff977f" d="M3 5h2v1H3z" />}
    </svg>
  );
}

export function Choice({
  label,
  value,
  options,
  change,
  children,
}: {
  label: string;
  value: string;
  options: { value: string; label: string }[];
  change: (v: string) => void;
  children: ReactNode;
}) {
  return (
    <label className="choice">
      {children}
      <ChevronDown size={15} />
      <select aria-label={label} value={value} onChange={(e) => change(e.target.value)}>
        {options.map((o) => (
          <option key={o.value} value={o.value}>
            {o.label}
          </option>
        ))}
      </select>
    </label>
  );
}
export function Pill({ item, lane }: { item: Ref; lane: number }) {
  const Icon = item.kind === 'tag' ? Tag : GitBranch;
  return (
    <span className={'pill lane' + (lane % 5)}>
      <Icon size={13} />
      {item.name}
    </span>
  );
}
export function CopyHash({ sha }: { sha: string }) {
  const [state, set] = useState('');
  async function copy() {
    try {
      await navigator.clipboard.writeText(sha);
      set('Copied');
    } catch {
      set('Select to copy');
    }
    setTimeout(() => set(''), 2400);
  }
  return (
    <button className="hash" onClick={copy} title={sha} aria-label="Copy full commit SHA">
      <code>{sha.slice(0, 10)}</code>
      {state === 'Copied' ? <Check size={14} /> : <Copy size={14} />}
      {state && <span role="status">{state === 'Copied' ? state : sha}</span>}
    </button>
  );
}

export function Modal({
  title,
  close,
  children,
}: {
  title: string;
  close: () => void;
  children: ReactNode;
}) {
  const dialog = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = dialog.current!;
    d.showModal();
    return () => d.close();
  }, []);
  return (
    <dialog
      ref={dialog}
      onCancel={close}
      onClick={(e) => {
        if (e.target === dialog.current) close();
      }}
      aria-label={title}
    >
      <div>
        <header className="section">
          <h2>{title}</h2>
          <button onClick={close} aria-label="Close">
            <X size={20} />
          </button>
        </header>
        <div className="dialogBody">{children}</div>
      </div>
    </dialog>
  );
}
