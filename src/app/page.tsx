'use client'

import { useTheme } from 'next-themes'
import { GlassIcon } from '@/components/nexly/GlassIcon'
import { MetalFx } from 'metal-fx'
import { BotAvatar } from 'bot-avatars'
import { isRequestMode, readModelPreferences, requestModeForPreferences, type RequestMode } from '@/lib/model-preferences'

import { useCallback, useEffect, useRef, useState, type MouseEvent as ReactMouseEvent, type ReactNode, type CSSProperties } from 'react'
import { MessageContent, type Citation } from '@/components/genui'

/**
 * GS AI — Platform Command Centre (web preview)
 * Aeruo Kinetic design language: obsidian surfaces, aurora accent,
 * serif editorial display. This page exercises the SAME live API
 * contract (shared-contracts/openapi.yaml) that the Android/iOS
 * clients consume — including real SSE streaming, the assistant
 * catalogue, personas and per-conversation controls.
 *
 * PHASE 8.1 — REAL RESEARCH TRACE. The page now renders the backend's
 * actual search events (search.started → query → results → source
 * opening/reading/completed/failed → composing): every visible research
 * step corresponds 1:1 to a real backend action (§31 — no fake visuals,
 * no timers). Source cards open the real canonical URLs; [N] citation
 * markers in answers are tappable and resolve to the persisted source;
 * ambiguous news requests surface the backend's native quick choices.
 */

/** JSON with an honest failure. The send/attach paths surface `e.message`
 * verbatim, so a raw `res.json()` TypeError ("Failed to execute 'json' on
 * 'Response': Unexpected end of JSON input") leaked into the error surface
 * when a proxy/breaker answered with an empty body (raw: operator
 * screenshot, red error box + the '1 Issue' dev-overlay badge). Text-first
 * parsing turns every unreadable body into one readable sentence.
 */
async function readJson<T>(res: Response): Promise<T> {
  const text = await res.text()
  try {
    return JSON.parse(text) as T
  } catch {
    throw new Error(`GS backend answered HTTP ${res.status} with a body that is not readable JSON`)
  }
}

const C = {
  bg: 'var(--chat-bg)',
  surface: 'var(--chat-surface)',
  raised: 'var(--chat-raised)',
  container: 'var(--chat-container)',
  text: 'var(--chat-text)',
  muted: 'var(--chat-muted)',
  outline: 'var(--chat-outline)',
  accent: 'var(--chat-accent)',
  accentDeep: 'var(--chat-accentDeep)',
  danger: 'var(--chat-danger)',
} as const

const AURORA = 'linear-gradient(90deg, var(--chat-aurora))'

/**
 * FLASH MODE (Phase 3) — the composer's thinking-mode selector.
 * Existing conversations keep a per-conversation mode. A new conversation
 * starts from the shared Model Preferences setting; a manual composer choice
 * is copied into the new conversation when it is created. The server remains
 * responsible for selecting the actual model from message capability.
 */
type Mode = RequestMode
const MODE_STORAGE_PREFIX = 'gs.mode.'

function loadMode(conversationId: string | null): Mode {
  if (typeof window === 'undefined') return 'auto'
  if (conversationId) {
    try {
      const stored = window.localStorage.getItem(`${MODE_STORAGE_PREFIX}${conversationId}`)
      if (isRequestMode(stored)) return stored
    } catch {
      // Fall through to the shared preference when storage is unavailable.
    }
  }
  return requestModeForPreferences(readModelPreferences())
}

function storeMode(conversationId: string | null, mode: Mode): void {
  if (typeof window === 'undefined' || !conversationId) return
  try {
    window.localStorage.setItem(`${MODE_STORAGE_PREFIX}${conversationId}`, mode)
  } catch {
    // private-mode / storage-disabled — the current session still uses `mode`
  }
}

const MODE_META: Record<Mode, { label: string; hint: string }> = {
  flash: { label: 'Flash', hint: 'Instant replies' },
  thinking: { label: 'Thinking', hint: 'Deep reasoning' },
  auto: { label: 'Auto', hint: 'System decides' },
}

type AttachmentPreviewData = {
  id: string
  kind: string
  displayName: string
  mimeType?: string
  byteSize?: number
  url?: string
}

type PendingAttachment = AttachmentPreviewData & { uploading?: boolean }

type ConversationInfo = {
  id: string
  title: string
  modelId?: string
  pinned: boolean
  archived: boolean
  assistantId?: string
  assistantName?: string
  updatedAt: string
}

type AssistantInfo = {
  id: string
  slug: string
  name: string
  description: string
  category: string
  starters: string[]
  published: boolean
  favourite: boolean
  uses: number
  rating: number
}

/* ---------- PHASE 8.1 research-trace types (wire: docs/search-event-protocol.md) ---------- */

type SourceCard = {
  ordinal: number
  title: string
  url: string
  domain: string
  snippet?: string
  publishedDate?: string | null
  status?: string
  used?: boolean
}

type TraceStep = { id: string; icon: string; text: string; tone?: 'ok' | 'fail' | 'live' }

// PHASE 8.2 §16 — engine display names for the per-engine trace rows.
const ENGINE_LABELS: Record<string, string> = {
  'bing-news-rss': 'Bing News',
  'google-news-rss': 'Google News',
  'bing-web': 'Bing Web',
  'duckduckgo-lite': 'DuckDuckGo',
  wikipedia: 'Wikipedia',
  searxng: 'SearXNG',
  'z-ai': 'GS Web',
  openlibrary: 'Open Library',
  gutenberg: 'Gutenberg',
  arxiv: 'arXiv',
  crossref: 'Crossref',
  // Only ever present when TREG_TOKEN is configured (see lib/search/engines.ts).
  treg: 'WebAccess',
  // Only ever present when BRAVE_API_KEY is configured.
  brave: 'Brave',
}

type ClarifyChoices = { question: string; options: { id: string; label: string }[] }

type ChatMessage = {
  id: string
  role: 'user' | 'assistant'
  content: string
  attachments?: AttachmentPreviewData[]
  sources?: SourceCard[]
  traceSummary?: string
  clarifyOptions?: ClarifyChoices | null
}

function humanAttachmentSize(bytes?: number): string {
  if (typeof bytes !== 'number' || !Number.isFinite(bytes) || bytes < 0) return 'Size unavailable'
  if (bytes < 1024) return `${bytes} B`
  const units = ['KB', 'MB', 'GB']
  let size = bytes / 1024
  let unit = 0
  while (size >= 1024 && unit < units.length - 1) { size /= 1024; unit++ }
  return `${size < 10 ? size.toFixed(1) : Math.round(size)} ${units[unit]}`
}

function attachmentKindLabel(kind: string): string {
  switch (kind.toLowerCase()) {
    case 'image': return 'Image'
    case 'video': return 'Video'
    case 'audio': return 'Audio'
    case 'pdf': return 'PDF'
    default: return 'File'
  }
}

/** Native browser media controls inside the existing user bubble; URLs stay
 * same-origin and are derived from the server-owned attachment id. */
function MessageAttachmentPreviews({ attachments }: { attachments: AttachmentPreviewData[] }) {
  return (
    <div className="mb-2 flex max-w-full flex-col gap-2">
      {attachments.map((attachment) => {
        const kind = attachment.kind.toLowerCase()
        const mime = (attachment.mimeType ?? '').toLowerCase().split(';')[0]
        const url = `/api/v1/files/${encodeURIComponent(attachment.id)}`
        const isImage = kind === 'image' || mime.startsWith('image/')
        const isVideo = kind === 'video' || mime.startsWith('video/')
        const isAudio = kind === 'audio' || mime.startsWith('audio/')
        const isPdf = kind === 'pdf' || mime === 'application/pdf'
        const isSafeText = ['text/plain', 'text/markdown', 'text/csv', 'application/json'].includes(mime)
        const isDocument = !isImage && !isVideo && !isAudio
        const canEmbedDocument = isPdf || isSafeText
        const label = isImage ? 'Image' : isVideo ? 'Video' : isAudio ? 'Audio' : isPdf ? 'PDF' : 'Document'
        return (
          <div key={attachment.id} className="max-w-full overflow-hidden rounded-xl border" style={{ borderColor: C.outline, background: C.surface }}>
            {isImage && (
              <a href={url} target="_blank" rel="noreferrer noopener" aria-label={`Open image ${attachment.displayName}`}>
                <img src={url} alt={attachment.displayName} loading="lazy" className="block max-h-64 w-full bg-white object-contain" />
              </a>
            )}
            {isVideo && (
              <video src={url} controls playsInline preload="metadata" aria-label={attachment.displayName}
                className="block max-h-64 w-full bg-black object-contain" />
            )}
            {isAudio && (
              <div className="px-3 pt-3">
                <audio src={url} controls preload="metadata" aria-label={attachment.displayName} className="w-full" />
              </div>
            )}
            {isDocument && canEmbedDocument && (
              <iframe src={url} title={`Preview ${attachment.displayName}`} loading="lazy" sandbox={isPdf ? undefined : ''}
                className="block h-56 w-full border-0 bg-white" />
            )}
            {isDocument && !canEmbedDocument && (
              <div className="flex h-16 items-center gap-3 px-3" style={{ background: C.container }}>
                <span className="flex h-9 min-w-9 items-center justify-center rounded-lg border px-1.5 text-[10px] font-bold" style={{ borderColor: C.outline, color: C.accentDeep, background: C.surface }}>
                  {attachment.displayName.split('.').pop()?.slice(0, 4).toUpperCase() || 'FILE'}
                </span>
                <span className="truncate text-xs" style={{ color: C.muted }}>Document preview</span>
              </div>
            )}
            <div className="flex min-w-0 items-center justify-between gap-3 px-3 py-2">
              <div className="min-w-0">
                <div className="truncate text-xs font-medium" style={{ color: C.text }}>{attachment.displayName}</div>
                <div className="text-[10px]" style={{ color: C.muted }}>{label} · {humanAttachmentSize(attachment.byteSize)}</div>
              </div>
              {isDocument && (
                <a href={url} target="_blank" rel="noreferrer noopener" className="shrink-0 text-[11px] font-medium underline" style={{ color: C.accentDeep }}>
                  Open
                </a>
              )}
            </div>
          </div>
        )
      })}
    </div>
  )
}

/* ---------- small helpers ---------- */

function relTime(iso: string): string {
  const diff = Date.now() - new Date(iso).getTime()
  const m = Math.floor(diff / 60_000)
  if (m < 1) return 'now'
  if (m < 60) return `${m}m ago`
  const h = Math.floor(m / 60)
  if (h < 24) return `${h}h ago`
  const d = Math.floor(h / 24)
  return `${d}d ago`
}

function greet(): string {
  const h = new Date().getHours()
  if (h < 5) return 'Working late'
  if (h < 12) return 'Good morning'
  if (h < 18) return 'Good afternoon'
  return 'Good evening'
}

function fmtUses(n: number): string {
  return n >= 1000 ? `${(n / 1000).toFixed(n >= 10_000 ? 0 : 1)}k` : String(n)
}

function domainInitial(domain: string): string {
  return (domain.replace(/^www\./, '')[0] ?? 'W').toUpperCase()
}

function shortDate(iso?: string | null): string | null {
  if (!iso) return null
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return null
  return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
}

const CATEGORY_LABELS: Record<string, string> = {
  research: 'Research',
  writing: 'Writing',
  coding: 'Coding',
  productivity: 'Productivity',
  learning: 'Learning',
  general: 'General',
}

/* ---------- PHASE 8.1 building blocks ---------- */

/** One real research step — rendered verbatim from backend events. */
function SearchTracePanel({ steps, phase }: { steps: TraceStep[]; phase: string | null }) {
  const phaseLabel =
    phase === 'searching'
      ? 'Searching the web'
      : phase === 'working'
        ? 'Reading sources'
        : phase === 'search_failed'
          ? 'Search failed'
          : phase === 'composing'
            ? 'Composing'
            : phase === 'generating'
              ? 'Generating answer'
              : phase === 'checking'
                ? 'Rechecking answer'
                : null
  return (
    <div
      className="rounded-xl border px-3.5 py-3"
      style={{ background: C.container, borderColor: C.outline }}
      aria-label="Live activity"
      aria-live="polite"
    >
      <div className="mb-2 flex items-center gap-2">
        <span
          className="inline-block h-1.5 w-1.5 animate-pulse rounded-full"
          style={{ background: C.accent }}
        />
        <span className="text-[11px] font-semibold uppercase tracking-wider" style={{ color: C.accent }}>
          {phaseLabel ?? 'Researching'}
        </span>
      </div>
      <ul className="space-y-1.5">
        {steps.map((s) => (
          <li key={s.id} className="flex items-start gap-2 text-xs leading-relaxed" style={{ color: s.tone === 'fail' ? C.danger : s.tone === 'ok' ? C.text : C.muted }}>
            <span className="mt-[1px] w-3.5 shrink-0 text-center" style={{ color: s.tone === 'fail' ? C.danger : C.accent }} aria-hidden="true">
              <GlassIcon name={s.icon} size={12} tile={18} />
            </span>
            <span className="min-w-0 flex-1">
              <span className="font-medium">{s.text}</span>
            </span>
          </li>
        ))}
      </ul>
    </div>
  )
}

/** Compact source card — favicon when reachable, monogram always. */
function SourceCardView({ s }: { s: SourceCard }) {
  const [imgOk, setImgOk] = useState(true)
  const cited = s.used !== false
  return (
    <a
      href={s.url}
      target="_blank"
      rel="noopener noreferrer"
      className="gs-card block w-full min-w-0 rounded-xl border p-3"
      style={{
        background: C.container,
        borderColor: cited ? C.outline : C.outline,
        opacity: cited ? 1 : 0.75,
      }}
      aria-label={`Source ${s.ordinal}: ${s.title} (${s.domain})`}
    >
      <div className="flex items-start gap-2.5">
        <span
          className="relative flex h-8 w-8 shrink-0 items-center justify-center overflow-hidden rounded-lg text-[11px] font-semibold"
          style={{ background: C.raised, color: C.accent }}
        >
          {imgOk && (
            <img
              src={`https://icons.duckduckgo.com/ip3/${s.domain}.ico`}
              alt=""
              width={16}
              height={16}
              className="absolute inset-0 m-auto"
              onError={() => setImgOk(false)}
            />
          )}
          <span aria-hidden={imgOk}>{domainInitial(s.domain)}</span>
        </span>
        <span className="min-w-0 flex-1">
          <span className="flex items-center gap-1.5">
            <span
              className="flex h-4 w-4 shrink-0 items-center justify-center rounded text-[9px] font-bold"
              style={{ background: 'rgba(var(--chat-tint-rgb),0.14)', color: C.accent }}
            >
              {s.ordinal}
            </span>
            <span className="truncate text-[11px] font-medium" style={{ color: C.muted }}>
              {s.domain}
              {shortDate(s.publishedDate) ? ` · ${shortDate(s.publishedDate)}` : ''}
            </span>
          </span>
          <span className="mt-0.5 line-clamp-2 block text-xs leading-snug" style={{ color: C.text }}>
            {s.title}
          </span>
          {s.status === 'snippet_only' && (
            <span className="mt-0.5 block text-[10px]" style={{ color: C.muted }}>
              headline only — not retrieved
            </span>
          )}
        </span>
      </div>
    </a>
  )
}

function SourceCards({ sources }: { sources: SourceCard[] }) {
  if (sources.length === 0) return null
  return (
    <div className="mt-2">
      <p className="mb-1.5 text-[10px] font-semibold uppercase tracking-wider" style={{ color: C.muted }}>
        Sources · {sources.filter((s) => s.used !== false).length} used
      </p>
      <div className="grid gap-2 sm:grid-cols-2">
        {sources.map((s) => (
          <SourceCardView key={`${s.ordinal}-${s.url}`} s={s} />
        ))}
      </div>
    </div>
  )
}

/**
 * Answer text with tappable [N] citations. A marker resolves ONLY to a
 * persisted source with that ordinal — unmatched markers stay plain text
 * (the server already strips dead ones before persistence).
 */
function AnswerText({ text, sources }: { text: string; sources?: SourceCard[] }) {
  const nodes: ReactNode[] = []
  const re = /[\[【〚［]\s*(\d{1,2})\s*[\]】〛］]/g
  let last = 0
  let key = 0
  for (const m of text.matchAll(re)) {
    const idx = m.index ?? 0
    if (idx > last) nodes.push(<span key={`t${key++}`}>{text.slice(last, idx)}</span>)
    const n = Number.parseInt(m[1], 10)
    const src = sources?.find((s) => s.ordinal === n)
    if (src) {
      nodes.push(
        <button
          key={`c${key++}`}
          onClick={() => window.open(src.url, '_blank', 'noopener,noreferrer')}
          aria-label={`Open citation ${n}: ${src.title}`}
          title={`${src.title} — ${src.domain}`}
          className="mx-0.5 inline-flex h-4 min-w-4 cursor-pointer items-center justify-center rounded px-1 align-[2px] text-[10px] font-bold transition-colors hover:brightness-125"
          style={{ background: 'rgba(var(--chat-tint-rgb),0.16)', color: C.accent }}
        >
          {n}
        </button>
      )
    } else {
      nodes.push(<span key={`c${key++}`}>{m[0]}</span>)
    }
    last = idx + m[0].length
  }
  if (last < text.length) nodes.push(<span key={`t${key++}`}>{text.slice(last)}</span>)
  return <>{nodes}</>
}

/** Native quick choices for an ambiguous news request (§6) — conversation controls, not screens. */
function ClarifyChips({ clarify, onPick }: { clarify: ClarifyChoices; onPick: (label: string) => void }) {
  return (
    <div className="flex justify-start">
      <div
        className="max-w-[92%] rounded-2xl rounded-bl-md border px-4 py-3"
        style={{ background: C.raised, borderColor: C.outline }}
      >
        <p className="text-sm leading-relaxed">{clarify.question}</p>
        <div className="mt-2.5 flex flex-wrap gap-1.5">
          {clarify.options.map((o) => (
            <button
              key={o.id}
              onClick={() => onPick(o.label)}
              className="rounded-full border px-3 py-1.5 text-xs font-medium transition-all hover:border-[#FF9142] active:scale-95"
              style={{ borderColor: C.outline, color: C.text, background: C.container }}
              aria-label={`Ask for ${o.label} news`}
            >
              {o.label}
            </button>
          ))}
        </div>
      </div>
    </div>
  )
}

function ComposerMetalFx({ children }: { children: ReactNode }) {
  const [mounted, setMounted] = useState(false)

  useEffect(() => {
    const frame = window.requestAnimationFrame(() => setMounted(true))
    return () => window.cancelAnimationFrame(frame)
  }, [])

  // metal-fx chooses different markup depending on WebGL support. Keep the
  // send button identical through hydration, then attach the visual effect.
  if (!mounted) return <span className="shrink-0">{children}</span>
  return (
    <MetalFx variant="circle" preset="silver" theme="auto" strength={0.88} innerShadow className="shrink-0">
      {children}
    </MetalFx>
  )
}

function AssistantAvatar({ dark, working = false }: { dark: boolean; working?: boolean }) {
  return (
    <BotAvatar
      type="clover"
      state={working ? 'working' : 'default'}
      size={28}
      color="#2FCB7A"
      theme={dark ? 'dark' : 'light'}
      interactive={false}
      aria-label={working ? 'Assistant response in progress' : 'Assistant response'}
    />
  )
}

/* ---------- page ---------- */

export default function Home() {
  const { resolvedTheme } = useTheme()
  const dark = resolvedTheme === 'dark'
  const [historyAvailable, setHistoryAvailable] = useState<boolean | null>(null)
  const [catalogAvailable, setCatalogAvailable] = useState<boolean | null>(null)
  const [health, setHealth] = useState<'checking' | 'ok' | 'down'>('checking')
  const [conversations, setConversations] = useState<ConversationInfo[]>([])
  const [assistants, setAssistants] = useState<AssistantInfo[]>([])
  const [category, setCategory] = useState<string>('all')

  const [conversationId, setConversationId] = useState<string | null>(null)
  const [activeAssistant, setActiveAssistant] = useState<{ id: string; name: string } | null>(null)
  const [historyLoading, setHistoryLoading] = useState(false)
  const [messages, setMessages] = useState<ChatMessage[]>([])
  const [draft, setDraft] = useState('')
  const [streamText, setStreamText] = useState('')
  const [isStreaming, setIsStreaming] = useState(false)
  // REASONING TRACE (chat-reasoning panel): the model's thinking stream, shown
  // in a collapsible quiet panel above the answer. Open while the model
  // thinks, auto-collapses when the first answer token lands (reopenable);
  // the seconds label is the MEASURED span from first reasoning delta to
  // first answer delta, never a timer.
  const [reasoningText, setReasoningText] = useState('')
  const [reasoningOpen, setReasoningOpen] = useState(true)
  const [reasoningStart, setReasoningStart] = useState<number | null>(null)
  const [reasoningEnd, setReasoningEnd] = useState<number | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [copiedIdx, setCopiedIdx] = useState<number | null>(null)
  const [startingChat, setStartingChat] = useState<string | null>(null)

  // FLASH MODE (Phase 3) — composer sheet state.
  const [mode, setMode] = useState<Mode>('auto')
  const [sheetOpen, setSheetOpen] = useState(false)
  const [pendingAttachments, setPendingAttachments] = useState<PendingAttachment[]>([])
  const fileInputRef = useRef<HTMLInputElement | null>(null)
  const imageInputRef = useRef<HTMLInputElement | null>(null)

  // Mode persists per conversation; a new chat reads/writes the 'new' slot and
  // the choice carries into the conversation when it is created.
  useEffect(() => {
    setMode(loadMode(conversationId))
  }, [conversationId])

  const changeMode = useCallback(
    (next: Mode) => {
      setMode(next)
      storeMode(conversationId, next)
    },
    [conversationId]
  )

  // PHASE 8.1 live research state — every entry originates from a real SSE event.
  const [trace, setTrace] = useState<TraceStep[]>([])
  const [liveSources, setLiveSources] = useState<SourceCard[]>([])
  const [phase, setPhase] = useState<string | null>(null)
  const [clarify, setClarify] = useState<ClarifyChoices | null>(null)
  const traceIdRef = useRef(0)

  const abortRef = useRef<AbortController | null>(null)
  const accRef = useRef('')
  const scrollRef = useRef<HTMLDivElement | null>(null)
  // PHASE 2 — background-runs transport flag (from /api/health).
  const backgroundRunsRef = useRef<boolean>(false)
  // Latest `send`, callable from deferred starter sends without stale closures.
  const sendRef = useRef<(override?: string) => void>(() => undefined)

  /* ----- data loading ----- */

  const loadStatus = useCallback(async () => {
    const [health, history, catalog] = await Promise.allSettled([
      fetch('/api/health').then(response => response.json()),
      fetch('/api/v1/conversations?limit=8').then(response => response.ok ? response.json() : null),
      fetch('/api/v1/assistants').then(response => response.ok ? response.json() : null),
    ])
    const status = health.status === 'fulfilled' ? health.value : null
    setHealth(status?.status === 'ok' ? 'ok' : 'down')
    backgroundRunsRef.current = status?.backgroundRuns === true

    const recent = history.status === 'fulfilled' ? history.value?.items : null
    const available = catalog.status === 'fulfilled' ? catalog.value?.items : null
    setHistoryAvailable(Array.isArray(recent))
    setCatalogAvailable(Array.isArray(available))
    if (Array.isArray(recent)) setConversations(recent)
    if (Array.isArray(available)) setAssistants(available)
  }, [])

  useEffect(() => {
    loadStatus()
  }, [loadStatus])

  useEffect(() => {
    scrollRef.current?.scrollTo({ top: scrollRef.current.scrollHeight, behavior: 'smooth' })
  }, [messages, streamText, trace])

  const loadHistory = useCallback(async (id: string) => {
    setHistoryLoading(true)
    try {
      const data = await fetch(`/api/v1/conversations/${id}/messages`).then((r) => r.json())
      const items = (data?.items ?? []) as {
        id: string
        role: string
        content: string
        attachments?: AttachmentPreviewData[]
        sources?: SourceCard[]
        clarifyOptions?: string | null
      }[]
      setMessages(
        items
          .filter((m) => m.role === 'user' || m.role === 'assistant')
          .map((m) => {
            let clarifyChoices: ClarifyChoices | null = null
            if (m.clarifyOptions) {
              try {
                const parsed = JSON.parse(m.clarifyOptions) as ClarifyChoices
                if (parsed?.question && Array.isArray(parsed.options)) clarifyChoices = parsed
              } catch {
                // malformed persisted options — ignore
              }
            }
            return {
              id: m.id,
              role: m.role as 'user' | 'assistant',
              content: m.content,
              ...(m.attachments && m.attachments.length > 0 ? { attachments: m.attachments } : {}),
              ...(m.sources && m.sources.length > 0 ? { sources: m.sources } : {}),
              ...(clarifyChoices ? { clarifyOptions: clarifyChoices } : {}),
            }
          })
      )
    } catch {
      setError('Could not load this conversation.')
    } finally {
      setHistoryLoading(false)
    }
  }, [])

  const openConversation = useCallback(
    (c: ConversationInfo) => {
      if (isStreaming) abortRef.current?.abort()
      setConversationId(c.id)
      setActiveAssistant(c.assistantId ? { id: c.assistantId, name: c.assistantName ?? 'Assistant' } : null)
      setMessages([])
      setStreamText('')
      setTrace([])
      setLiveSources([])
      setPhase(null)
      setClarify(null)
      setError(null)
      void loadHistory(c.id)
    },
    [isStreaming, loadHistory]
  )

  const newChat = useCallback(() => {
    if (isStreaming) abortRef.current?.abort()
    setConversationId(null)
    setActiveAssistant(null)
    setMessages([])
    setStreamText('')
    setTrace([])
    setLiveSources([])
    setPhase(null)
    setClarify(null)
    setError(null)
  }, [isStreaming])

  const deleteConversation = useCallback(
    (id: string, e: ReactMouseEvent) => {
      e.stopPropagation()
      setConversations((prev) => prev.filter((c) => c.id !== id))
      if (conversationId === id) newChat()
      fetch(`/api/v1/conversations/${id}`, { method: 'DELETE' }).catch(() => undefined)
    },
    [conversationId, newChat]
  )

  const toggleFavourite = useCallback((a: AssistantInfo) => {
    setAssistants((prev) => prev.map((x) => (x.id === a.id ? { ...x, favourite: !x.favourite } : x)))
    fetch(`/api/v1/assistants/${a.id}`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ favourite: !a.favourite }),
    }).catch(() => undefined)
  }, [])

  const startAssistantChat = useCallback(
    (a: AssistantInfo, starter?: string) => {
      setStartingChat(a.id)
      fetch('/api/v1/conversations', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ title: starter ?? a.name, assistantId: a.id }),
      })
        .then((r) => r.json())
        .then((created) => {
          setConversations((prev) => [
            {
              id: created.id,
              title: created.title ?? a.name,
              pinned: false,
              archived: false,
              assistantId: a.id,
              assistantName: a.name,
              updatedAt: new Date().toISOString(),
            },
            ...prev,
          ])
          const initialMode = requestModeForPreferences(readModelPreferences())
          storeMode(created.id, initialMode)
          setMode(initialMode)
          setConversationId(created.id)
          setActiveAssistant({ id: a.id, name: a.name })
          setMessages([])
          setStreamText('')
          setTrace([])
          setLiveSources([])
          setPhase(null)
          setClarify(null)
          if (starter) {
            setTimeout(() => sendRef.current(starter), 60)
          }
        })
        .catch(() => setError('Could not start this chat.'))
        .finally(() => setStartingChat(null))
    },
    []
  )

  /* ----- the send path (PHASE 8.1: full research-trace event handling) ----- */

  const send = useCallback(
    async (override?: string) => {
      const text = (override ?? draft).trim()
      if (isStreaming) return
      const attachmentsUploading = pendingAttachments.some((a) => a.uploading)
      if (attachmentsUploading) return
      const sentAttachments = pendingAttachments.map((a) => ({
        id: a.id,
        kind: a.kind,
        displayName: a.displayName,
        mimeType: a.mimeType,
        byteSize: a.byteSize,
        url: a.url,
      }))
      if (!text && sentAttachments.length === 0) return
      const attachmentIds = sentAttachments.map((a) => a.id)
      setDraft('')
      setPendingAttachments([])
      setError(null)
      setTrace([])
      setLiveSources([])
      setPhase(null)
      setClarify(null)
      setReasoningText('')
      setReasoningOpen(true)
      setReasoningStart(null)
      setReasoningEnd(null)
      setMessages((prev) => [...prev, {
        id: crypto.randomUUID(),
        role: 'user',
        content: text,
        ...(sentAttachments.length > 0 ? { attachments: sentAttachments } : {}),
      }])
      setIsStreaming(true)

      const controller = new AbortController()
      abortRef.current = controller
      let convId = conversationId
      const traceSteps: TraceStep[] = []
      const sourceByOrdinal = new Map<number, SourceCard>()
      let traceSummary: string | undefined
      let finalClarify: ClarifyChoices | null = null

      const pushStep = (icon: string, text: string, tone?: TraceStep['tone']) => {
        traceSteps.push({ id: `s${++traceIdRef.current}`, icon, text, tone })
        setTrace([...traceSteps])
      }

      try {
        if (!convId) {
          const created = await fetch('/api/v1/conversations', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ title: text.slice(0, 40) }),
          }).then((r) => readJson<{ id: string }>(r))
          convId = created?.id ?? null
          if (convId) storeMode(convId, mode)
          setConversationId(convId)
        }
        if (!convId) throw new Error('Could not create conversation')

        // PHASE 1/2 — transport selection. When the deployment has
        // BACKGROUND_RUNS on, the turn is started detached
        // (POST /api/v1/messages/start → {streamId, runId}) and consumed via
        // EventSource on /api/v1/stream/{streamId} — auto-reconnecting with
        // Last-Event-ID — falling back to HTTP polling after 3 failed SSE
        // attempts. Otherwise the legacy inline SSE POST is used unchanged.
        // ALL transports share the ONE chunk consumer below, so rendering
        // behavior is identical whichever transport serves the turn.
        let finalized = false
        let acc = ''
        let errorMessage: string | null = null
        const handleChunk = (eventName: string, dataRaw: string): 'continue' | 'done' | 'error' => {
          try {
            const event = { event: eventName, data: dataRaw }
            if (event.event === 'delta') {
              // First answer token closes the thinking phase (panel collapses;
              // the measured span freezes — no live counter, no timer).
              setReasoningEnd((prev) => prev ?? Date.now())
              setReasoningOpen(false)
              acc += event.data ?? ''
              accRef.current = acc
              setStreamText(acc)
            } else if (event.event === 'reasoning') {
              try {
                const p = JSON.parse(event.data || '{}') as { delta?: unknown }
                if (typeof p.delta === 'string' && p.delta) {
                  setReasoningStart((prev) => prev ?? Date.now())
                  setReasoningText((prev) => prev + p.delta)
                }
              } catch {
                /* malformed reasoning frame — skip, never break the stream */
              }
            } else if (event.event === 'status') {
              setPhase(event.data)
              if (event.data === 'search_failed') {
                pushStep('circle-x', 'The search could not be completed', 'fail')
              }
            } else if (event.event === 'reset') {
              // A real server-side check rejected a provisional draft. Replace
              // it before retry deltas; never concatenate the two answers.
              acc = ''
              accRef.current = ''
              setStreamText('')
            } else if (event.event === 'search') {
              const p = JSON.parse(event.data)
              if (p.type === 'started') {
                pushStep('search', `Searching — “${p.label ?? ''}”`)
              } else if (p.type === 'engines') {
                // 8.2 §16 — per-engine truth (✓ ok · ✕ failed · – empty).
                for (const e of Array.isArray(p.engines) ? p.engines : []) {
                  const name = ENGINE_LABELS[e.id] ?? e.id
                  if (e.status === 'ok') pushStep('circle-check', `${name} — ${e.count ?? 0} results`, 'ok')
                  else if (e.status === 'failed') pushStep('circle-x', `${name} — ${e.error ?? 'failed'}`, 'fail')
                  else pushStep('minus', `${name} — no results`, undefined)
                }
              } else if (p.type === 'results') {
                pushStep('circle-check', `Found ${p.found} results${Array.isArray(p.engines) && p.engines.length ? ` · ${p.engines.join(', ')}` : ''}`, 'ok')
              } else if (p.type === 'round') {
                pushStep('circle-check', `${p.sourcesVerified} source${p.sourcesVerified === 1 ? '' : 's'} verified${p.syndicatedGroups ? ` · ${p.syndicatedGroups} syndicated group${p.syndicatedGroups === 1 ? '' : 's'}` : ''}`, 'ok')
              } else if (p.type === 'failed') {
                pushStep('circle-x', `Search failed — ${p.reason ?? 'unknown'}`, 'fail')
              } else if (p.type === 'completed') {
                traceSummary = `Searched ${p.queries} ${p.queries === 1 ? 'query' : 'queries'} · read ${p.retrieved} of ${p.sources} sources`
              }
            } else if (event.event === 'research') {
              // 8.2 §28 — research-level truth (protocol v2).
              const p = JSON.parse(event.data)
              if (p.type === 'round_completed') {
                pushStep('circle-check', `Round ${p.round}: ${p.read ?? 0} read · ${p.failed ?? 0} failed${p.syndicatedGroups ? ` · ${p.syndicatedGroups} syndicated` : ''}`, 'ok')
              } else if (p.type === 'synthesis_started') {
                pushStep('pencil', 'Composing grounded answer…', 'live')
              } else if (p.type === 'completed') {
                const secs = p.totalMs ? ` · ${(p.totalMs / 1000).toFixed(1)}s` : ''
                traceSummary = `Searched ${p.queries} ${p.queries === 1 ? 'query' : 'queries'} · read ${p.retrieved} of ${p.sources} sources${secs}`
              } else if (p.type === 'failed') {
                const last = traceSteps[traceSteps.length - 1]
                if (!last || !last.text.startsWith('Search failed')) {
                  pushStep('circle-x', `Research failed — ${p.reason ?? 'unknown'}`, 'fail')
                }
              }
            } else if (event.event === 'source') {
              const p = JSON.parse(event.data)
              const ordinal = p.source?.ordinal ?? p.ordinal
              if (p.type === 'discovered' && p.source) {
                sourceByOrdinal.set(ordinal, p.source as SourceCard)
                setLiveSources([...sourceByOrdinal.values()].sort((a, b) => a.ordinal - b.ordinal))
              } else if (p.type === 'opening' || p.type === 'reading') {
                const s = sourceByOrdinal.get(ordinal)
                pushStep('external-link', `Reading ${s?.domain ?? `source ${ordinal}`}…`, 'live')
              } else if (p.type === 'completed' || p.type === 'read') {
                // protocol v2 — `read` is canonical, `completed` the v1 alias;
                // both arrive, the transition is idempotent (one step only).
                const s = sourceByOrdinal.get(ordinal)
                const alreadyRead = s?.status === 'retrieved'
                if (s) {
                  s.status = 'retrieved'
                  if (p.publishedDate) s.publishedDate = p.publishedDate
                  setLiveSources([...sourceByOrdinal.values()].sort((a, b) => a.ordinal - b.ordinal))
                }
                if (!alreadyRead) {
                  pushStep('circle-check', `Read ${s?.domain ?? `source ${ordinal}`} — ${(s?.title ?? '').slice(0, 70)}`, 'ok')
                }
              } else if (p.type === 'failed') {
                const s = sourceByOrdinal.get(ordinal)
                pushStep('circle-x', `${s?.domain ?? `source ${ordinal}`} — ${p.reason ?? 'failed'}`, 'fail')
              }
            } else if (event.event === 'clarify') {
              const p = JSON.parse(event.data)
              if (p?.question && Array.isArray(p.options)) {
                finalClarify = { question: p.question, options: p.options }
                setClarify(finalClarify)
              }
            } else if (event.event === 'done') {
              finalized = true
              const saved = typeof event.data === 'string' ? JSON.parse(event.data) : event.data
              const doneSources: SourceCard[] = Array.isArray(saved?.sources)
                ? saved.sources.map((s: SourceCard) => ({ ...s, used: s.used ?? true }))
                : [...sourceByOrdinal.values()].sort((a, b) => a.ordinal - b.ordinal)
              // PHASE 8.1 — a clarification turn persists its quick choices;
              // attach them to the rendered message so the chips survive done.
              let doneClarify: ClarifyChoices | null = null
              if (typeof saved?.clarifyOptions === 'string' && saved.clarifyOptions) {
                try {
                  const parsed = JSON.parse(saved.clarifyOptions) as ClarifyChoices
                  if (parsed?.question && Array.isArray(parsed.options)) doneClarify = parsed
                } catch {
                  // malformed — ignore
                }
              }
              setMessages((prev) => [
                ...prev,
                {
                  id: typeof saved?.id === 'string' ? saved.id : crypto.randomUUID(),
                  role: 'assistant',
                  content: saved?.content ?? acc,
                  ...(doneSources.length > 0 ? { sources: doneSources } : {}),
                  ...(doneClarify ? { clarifyOptions: doneClarify } : {}),
                  ...(traceSummary ? { traceSummary } : {}),
                },
              ])
              setStreamText('')
              setTrace([])
              setLiveSources([])
              setPhase(null)
              setClarify(null)
              return 'done'
            } else if (event.event === 'error') {
              errorMessage = event.data || 'Stream error'
              return 'error'
            }
            return 'continue'
          } catch {
            /* keep-alive or partial line — skip */
            return 'continue'
          }
        }

        if (backgroundRunsRef.current) {
          // ---- BACKGROUND-RUNS TRANSPORT (PHASE 1/2) ----------------------
          const start = await fetch('/api/v1/messages/start', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              conversationId: convId,
              content: text,
              timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
              // FLASH MODE (Phase 3) — the composer's thinking mode.
              mode,
              ...(attachmentIds.length > 0 ? { attachments: attachmentIds } : {}),
            }),
            signal: controller.signal,
          })
          if (!start.ok) throw new Error(`Backend responded ${start.status}`)
          const started = (await readJson<{ streamId: string; runId: string }>(start))

          let sawFinal = false
          let cursor = ''
          const applyChunk = (c: { id?: string; event: string; data: string }) => {
            if (c.id) cursor = c.id
            const verdict = handleChunk(c.event, c.data)
            if (verdict === 'done') sawFinal = true
          }

          await new Promise<void>((resolve) => {
            let sseAttempts = 0
            const MAX_SSE_ATTEMPTS = 3
            let es: EventSource | null = null
            let pollTimer: ReturnType<typeof setInterval> | null = null
            let settled = false
            const stopAll = () => {
              if (settled) return
              settled = true
              es?.close()
              if (pollTimer) clearInterval(pollTimer)
              resolve()
            }
            controller.signal.addEventListener('abort', () => stopAll())

            // POLLING FALLBACK — EventSource failed 3 times in a row
            // (restrictive proxy / serverless): poll the turn endpoint
            // instead; it is a full substitute for the subscription.
            const startPolling = () => {
              es?.close()
              let polls = 0
              pollTimer = setInterval(async () => {
                polls++
                try {
                  const res = await fetch(
                    `/api/v1/turn/${started.runId}?after=${encodeURIComponent(cursor)}`
                  )
                  const data = (await res.json()) as {
                    final: string | null
                    chunks: { id: string; event: string; data: string }[]
                  }
                  for (const c of Array.isArray(data.chunks) ? data.chunks : []) applyChunk(c)
                  if (sawFinal || data.final || polls > 300) stopAll()
                } catch {
                  if (polls > 300) stopAll()
                }
              }, 2_000)
            }

            const connect = () => {
              es = new EventSource(`/api/v1/stream/${started.streamId}`)
              es.onmessage = (e) => {
                sseAttempts = 0
                if (e.lastEventId) cursor = e.lastEventId
                try {
                  const env = JSON.parse(e.data) as { event: string; data: string }
                  applyChunk(env)
                  const s = errorMessage !== null || sawFinal
                  if (s) stopAll()
                } catch {
                  /* keepalive comment or partial frame — EventSource ignores */
                }
              }
              es.onerror = () => {
                sseAttempts++
                if (sseAttempts >= MAX_SSE_ATTEMPTS) {
                  startPolling()
                }
                // otherwise EventSource auto-reconnects and sends
                // Last-Event-ID automatically — no manual logic needed.
              }
            }
            connect()
          })
          if (controller.signal.aborted) {
            // Stop-generation with background runs: detach the VIEW only —
            // the run continues server-side and persists (by design).
            const abortErr = new Error('Aborted') as Error & { name: string }
            abortErr.name = 'AbortError'
            throw abortErr
          }
          if (errorMessage !== null) throw new Error(errorMessage)
        } else {
          // ---- LEGACY INLINE SSE (unchanged transport) --------------------
          const res = await fetch(`/api/v1/conversations/${convId}/messages`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              content: text,
              stream: true,
              // PHASE 8.3 §11 — real timezone-aware time capability: the client
              // supplies its IANA zone so the backend clock answers in local time.
              timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
              // FLASH MODE (Phase 3) — the composer's thinking mode.
              mode,
              ...(attachmentIds.length > 0 ? { attachments: attachmentIds } : {}),
            }),
            signal: controller.signal,
          })
          if (!res.ok || !res.body) throw new Error(`Backend responded ${res.status}`)

          const reader = res.body.getReader()
          const decoder = new TextDecoder()
          let buffer = ''
          for (;;) {
            const { done, value } = await reader.read()
            if (done) break
            buffer += decoder.decode(value, { stream: true })
            const lines = buffer.split('\n')
            buffer = lines.pop() ?? ''
            for (const line of lines) {
              const trimmed = line.trim()
              if (!trimmed.startsWith('data:')) continue
              try {
                const event = JSON.parse(trimmed.slice(5).trim()) as { event: string; data: string }
                handleChunk(event.event, event.data)
              } catch {
                /* keep-alive or partial line — skip */
              }
            }
            if (finalized || errorMessage !== null) break
          }
          if (errorMessage !== null) throw new Error(errorMessage)
        }
        if (!finalized && convId) {
          // PHASE 8.1 — the turn runs detached server-side (the public
          // origin's outer proxy caps responses at ~30s; a research turn can
          // legitimately outlive that). The view may end without `done` while
          // the server still finishes and persists the answer — poll the
          // conversation briefly and adopt the completed message instead of
          // keeping a partial.
          let adopted = false
          for (let attempt = 0; attempt < 9 && !adopted; attempt++) {
            await new Promise((r) => setTimeout(r, attempt === 0 ? 600 : 4_000))
            try {
              const data = await fetch(`/api/v1/conversations/${convId}/messages`).then((r) => r.json())
              const items = (data?.items ?? []) as {
                id: string
                role: string
                content: string
                sources?: SourceCard[]
              }[]
              // Our turn's assistant message = the first assistant message
              // after OUR user message (matched by exact content).
              let after = false
              let landed: (typeof items)[number] | null = null
              for (const m of items) {
                if (!after && m.role === 'user' && m.content === text) after = true
                else if (after && m.role === 'assistant' && m.content.trim().length > 0) landed = m
              }
              if (landed) {
                const landedSources: SourceCard[] = Array.isArray(landed.sources)
                  ? landed.sources.map((s) => ({ ...s, used: s.used ?? true }))
                  : []
                setMessages((prev) => [
                  ...prev,
                  {
                    id: landed.id,
                    role: 'assistant',
                    content: landed.content,
                    ...(landedSources.length > 0 ? { sources: landedSources } : {}),
                  },
                ])
                adopted = true
              }
            } catch {
              // transient — keep polling
            }
          }
          if (!adopted && acc) {
            setMessages((prev) => [...prev, { id: crypto.randomUUID(), role: 'assistant', content: acc }])
          }
          setStreamText('')
          setTrace([])
          setLiveSources([])
          setPhase(null)
          setClarify(null)
        }
        loadStatus()
      } catch (e) {
        if ((e as Error).name !== 'AbortError') {
          setError(e instanceof Error ? e.message : 'Something went wrong')
        } else if (accRef.current) {
          // Stop-generation: keep whatever streamed before the interrupt.
          setMessages((prev) => [...prev, { id: crypto.randomUUID(), role: 'assistant', content: accRef.current }])
          setStreamText('')
        }
      } finally {
        setIsStreaming(false)
        abortRef.current = null
      }
    },
    [conversationId, draft, isStreaming, loadStatus, mode, pendingAttachments]
  )

  // Keep the ref fresh — the deferred starter path always calls the latest send.
  useEffect(() => {
    sendRef.current = send
  }, [send])

  const stop = useCallback(() => {
    abortRef.current?.abort()
  }, [])

  /** FLASH MODE (Phase 3) — upload picked files through the real uploads API. */
  const uploadFiles = useCallback(async (files: FileList | null) => {
    if (!files || files.length === 0) return
    for (const file of Array.from(files).slice(0, 4)) {
      const tempId = `pending-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`
      setPendingAttachments((prev) => [
        ...prev,
        {
          id: tempId,
          displayName: file.name,
          kind: file.type.startsWith('image/') ? 'image'
            : file.type.startsWith('video/') ? 'video'
              : file.type.startsWith('audio/') ? 'audio'
                : file.type === 'application/pdf' ? 'pdf' : 'document',
          mimeType: file.type || 'application/octet-stream',
          byteSize: file.size,
          uploading: true,
        },
      ])
      try {
        const form = new FormData()
        form.append('file', file)
        const res = await fetch('/api/v1/uploads', { method: 'POST', body: form })
        if (!res.ok) throw new Error(`upload failed (${res.status})`)
        const payload = await readJson<{ attachment?: AttachmentPreviewData }>(res)
        const saved = payload.attachment
        if (!saved?.id) throw new Error('Upload response did not include an attachment')
        setPendingAttachments((prev) =>
          prev.map((a) => a.id === tempId ? { ...saved, uploading: false } : a)
        )
      } catch {
        setPendingAttachments((prev) => prev.filter((a) => a.id !== tempId))
        setError('The attachment could not be uploaded.')
      }
    }
  }, [])

  const copyMessage = useCallback((idx: number, text: string) => {
    navigator.clipboard?.writeText(text).then(
      () => {
        setCopiedIdx(idx)
        setTimeout(() => setCopiedIdx((cur) => (cur === idx ? null : cur)), 1500)
      },
      () => undefined
    )
  }, [])

  const visibleAssistants =
    category === 'all' ? assistants : assistants.filter((a) => a.category === category)
  const categories = ['all', ...Array.from(new Set(assistants.map((a) => a.category)))]
  const activeConv = conversations.find((c) => c.id === conversationId)

  return (
    <div className="gs-shell-glow flex min-h-screen flex-col" style={{ backgroundColor: C.bg, color: C.text }}>
      <style>{`
        .gs-scroll::-webkit-scrollbar { width: 8px; height: 8px; }
        .gs-scroll::-webkit-scrollbar-thumb { background: ${C.outline}; border-radius: 9999px; }
        .gs-scroll::-webkit-scrollbar-thumb:hover { background: ${C.accentDeep}; }
        .gs-scroll::-webkit-scrollbar-track { background: transparent; }
        .gs-card { transition: transform .22s ease, border-color .22s ease, box-shadow .22s ease; box-shadow: 0 12px 30px rgba(var(--chat-shadow-rgb), .08); }
        .gs-card:hover { transform: translateY(-3px); border-color: ${C.accentDeep}; box-shadow: 0 18px 38px rgba(var(--chat-shadow-rgb), .14); }
        .gs-card .gs-hairline { transform: scaleX(0); transform-origin: left; transition: transform .25s ease; }
        .gs-card:hover .gs-hairline { transform: scaleX(1); }
        .gs-shell-glow { background-image: radial-gradient(circle at 12% 0%, rgba(var(--chat-glow-rgb), var(--chat-glow)), transparent 34%), radial-gradient(circle at 92% 8%, rgba(var(--chat-halo-rgb), .16), transparent 30%); }
        .gs-glass { box-shadow: 0 16px 40px rgba(var(--chat-shadow-rgb), .10); backdrop-filter: blur(18px); }
        .gs-soft-ring { box-shadow: 0 0 0 8px rgba(var(--chat-tint-rgb), .10), 0 16px 34px rgba(var(--chat-shadow-rgb), .14); }
      `}</style>

      {/* Header */}
      <header
        className="sticky top-0 z-20 border-b px-6 py-4 gs-glass"
        style={{ borderColor: C.outline, background: 'color-mix(in srgb, var(--chat-surface) 88%, transparent)', backdropFilter: 'blur(18px)' }}
      >
        <div className="mx-auto flex max-w-6xl items-center gap-4">
          <div
            className="gs-soft-ring flex h-11 w-11 items-center justify-center rounded-2xl font-serif text-lg font-semibold"
            style={{ background: C.container, color: C.accent }}
          >
            G
          </div>
          <div className="flex-1">
            <h1 className="font-serif text-xl font-semibold leading-tight">GS AI</h1>
            <p className="text-xs" style={{ color: C.muted }}>
              Grapsee Agency · platform command centre
            </p>
          </div>
          <a
            href="/benchmark-comparison.html"
            className="hidden rounded-full border px-3.5 py-1.5 text-xs font-medium transition-transform active:scale-95 sm:block"
            style={{ borderColor: C.outline, color: C.text }}
            aria-label="Open benchmark comparison page"
          >
            Benchmarks
          </a>
          <button
            onClick={newChat}
            className="mr-1 hidden rounded-full border px-3.5 py-1.5 text-xs font-medium transition-transform active:scale-95 sm:block"
            style={{ borderColor: C.outline, color: C.text }}
          >
            + New chat
          </button>
          <span
            className="inline-flex items-center gap-2 rounded-full border px-3 py-1.5 text-xs font-medium"
            style={{
              borderColor: health === 'ok' ? C.accent : C.outline,
              color: health === 'ok' ? C.accent : C.muted,
              background: health === 'ok' ? 'rgba(var(--chat-tint-rgb),0.10)' : 'transparent',
            }}
          >
            <span
              className={`h-2 w-2 rounded-full ${health === 'ok' ? 'animate-pulse' : ''}`}
              style={{ background: health === 'ok' ? C.accent : C.muted }}
            />
            {health === 'ok' ? 'API live' : health === 'checking' ? 'Checking…' : 'Chat health unconfirmed'}
          </span>
        </div>
      </header>

      <main className="mx-auto w-full max-w-6xl flex-1 px-6 py-8">
        {/* Greeting */}
        <section className="mb-8">
          <h2 className="max-w-2xl font-serif text-4xl font-semibold leading-[1.05] sm:text-5xl">Intelligence reimagined.<br /><span style={{ color: C.accentDeep }}>Discover a softer way to think.</span></h2>
          <p className="mt-3 max-w-xl text-sm leading-relaxed" style={{ color: C.muted }}>
            Ask, create, explore, and get things done with your personal GS AI companion.
          </p>
        </section>

        {/* Stats */}
        <section className="mb-8 grid grid-cols-1 gap-4 sm:grid-cols-3">
          <StatCard label="Conversations" value={historyAvailable ? String(conversations.length) : "—"} sub={historyAvailable === false ? "History unavailable" : "Recent"} />
          <StatCard label="Assistants" value={catalogAvailable ? String(assistants.length) : "—"} sub={catalogAvailable === false ? "Catalogue unavailable" : "Catalogue"} />
          <StatCard label="Mobile clients" value="2" sub="Android · iOS" />
        </section>

        <div className="grid grid-cols-1 gap-6 lg:grid-cols-5">
          {/* Left: conversations */}
          <section className="space-y-6 lg:col-span-2">
            <div>
              <SectionHeader title="Recent conversations" hint="click to reopen" />
              <div className="gs-scroll max-h-[22rem] space-y-2 overflow-y-auto pr-1">
                {conversations.map((c) => {
                  const active = c.id === conversationId
                  return (
                    <div key={c.id} className="group relative">
                      <button
                        onClick={() => openConversation(c)}
                        aria-current={active ? 'true' : undefined}
                        className="w-full rounded-xl border px-4 py-3 text-left transition-colors"
                        style={{
                          background: active ? C.raised : C.container,
                          borderColor: active ? C.accentDeep : C.outline,
                          borderLeft: active ? `2px solid ${C.accent}` : `2px solid transparent`,
                        }}
                      >
                        <span className="flex items-center gap-2 pr-7">
                          {c.pinned && (
                            <span
                              className="rounded px-1 py-0.5 text-[9px] font-semibold uppercase tracking-wide"
                              style={{ background: 'rgba(var(--chat-tint-rgb),0.12)', color: C.accent }}
                            >
                              pinned
                            </span>
                          )}
                          {c.assistantName && (
                            <span
                              className="truncate rounded px-1 py-0.5 text-[9px] font-semibold uppercase tracking-wide"
                              style={{ background: C.raised, color: C.muted }}
                            >
                              {c.assistantName}
                            </span>
                          )}
                        </span>
                        <span className="block truncate pr-7 text-sm font-medium">{c.title}</span>
                        <span className="block text-xs" style={{ color: C.muted }}>
                          {relTime(c.updatedAt)}
                        </span>
                      </button>
                      <button
                        onClick={(e) => deleteConversation(c.id, e)}
                        aria-label={`Delete ${c.title}`}
                        className="absolute right-2 top-2.5 hidden h-7 w-7 items-center justify-center rounded-lg border text-xs transition-colors hover:border-[#E5484D] hover:text-[#E5484D] group-hover:flex"
                        style={{ background: C.surface, borderColor: C.outline, color: C.muted }}
                      >
                        <GlassIcon name="x" size={12} tile={18} />
                      </button>
                    </div>
                  )
                })}
                {conversations.length === 0 && (
                  <p className="text-sm" style={{ color: C.muted }}>
                    {historyAvailable === null ? 'Loading conversations…' : historyAvailable ? 'No recent conversations.' : 'Could not load conversations.'}
                  </p>
                )}
              </div>
            </div>
          </section>

          {/* Right: live chat */}
          <section
            data-testid="chat-panel"
            className="flex flex-col rounded-2xl border lg:col-span-3"
            style={{ background: C.surface, borderColor: C.outline }}
          >
            <div className="flex items-center gap-2 border-b px-5 py-4" style={{ borderColor: C.outline }}>
              <span className="font-serif text-lg font-semibold">
                {activeConv?.title ?? 'Live streaming chat'}
              </span>
              {activeAssistant && (
                <span
                  className="inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-[10px] font-medium"
                  style={{ borderColor: C.accentDeep, color: C.accent, background: 'rgba(var(--chat-tint-rgb),0.10)' }}
                >
                  {activeAssistant.name}
                </span>
              )}
              <div className="flex-1" />
              {isStreaming && (
                <button
                  onClick={stop}
                  className="rounded-full border px-3 py-1 text-xs font-medium transition-transform active:scale-95"
                  style={{ borderColor: C.accent, color: C.accent }}
                >
                  Stop generating
                </button>
              )}
            </div>

            <div
              ref={scrollRef}
              className="gs-scroll flex-1 space-y-4 overflow-y-auto p-5"
              style={{ maxHeight: 520 }}
            >
              {historyLoading && (
                <div className="space-y-3 py-2" aria-label="Loading conversation">
                  {[80, 55, 70].map((w, i) => (
                    <div key={i} className="flex justify-start">
                      <div
                        className="h-9 animate-pulse rounded-2xl"
                        style={{ width: `${w}%`, background: C.raised }}
                      />
                    </div>
                  ))}
                </div>
              )}

              {!historyLoading && messages.length === 0 && !streamText && !isStreaming && (
                <div className="py-10 text-center">
                  <div
                    className="mx-auto mb-3 flex h-14 w-14 items-center justify-center rounded-full"
                    style={{ background: C.container }}
                  >
                    <span className="text-xs font-semibold" style={{ color: C.accent }} aria-hidden="true">
                      GS
                    </span>
                  </div>
                  <p className="font-serif text-lg">
                    {activeAssistant ? `Chatting with ${activeAssistant.name}` : 'Ask anything'}
                  </p>
                  <p className="mt-1 text-sm" style={{ color: C.muted }}>
                    {activeAssistant
                      ? 'This conversation follows the assistant persona — its instructions steer every reply.'
                      : 'Try “today’s technology news” — you will see the real research trace: what was searched, opened, read and cited.'}
                  </p>
                </div>
              )}

              {!historyLoading &&
                messages.map((m, i) =>
                  m.role === 'user' ? (
                    <div key={i} className="flex justify-end">
                      <div
                        className="max-w-[85%] rounded-2xl rounded-br-md px-4 py-3 text-sm leading-relaxed whitespace-pre-wrap"
                        style={{ background: 'rgba(var(--chat-tint-rgb),0.12)', color: C.text }}
                      >
                        {m.attachments && m.attachments.length > 0 && <MessageAttachmentPreviews attachments={m.attachments} />}
                        {m.content}
                      </div>
                    </div>
                  ) : (
                    <div key={i} className="group" data-testid="assistant-reply-row">
                      <div className="flex items-start gap-2">
                        <div className="mt-2.5 shrink-0">
                          <AssistantAvatar dark={dark} />
                        </div>
                        <div className="min-w-0 flex-1">
                          <div
                            data-testid="assistant-reply"
                            className="w-fit max-w-[92%] rounded-2xl rounded-bl-md px-4 py-3 text-sm leading-relaxed whitespace-pre-wrap"
                            style={{
                              background: C.raised,
                              color: C.text,
                              border: `1px solid ${C.outline}`,
                            }}
                          >
                            <MessageContent
                              responseScope={`${conversationId ?? 'draft'}:${m.id}`}
                              text={m.content}
                              dark={dark}
                              onPrompt={(prompt) => sendRef.current(prompt)}
                              citations={
                                m.sources?.map(
                                  (src): Citation => ({
                                    ordinal: src.ordinal,
                                    title: src.title,
                                    url: src.url,
                                    domain: src.domain,
                                  })
                                ) ?? undefined
                              }
                            />
                            <span className="mt-2 flex items-center gap-1.5 opacity-0 transition-opacity group-hover:opacity-100">
                              <button
                                onClick={() => copyMessage(i, m.content)}
                                aria-label="Copy reply"
                                className="inline-flex items-center gap-1 rounded-md border px-1.5 py-0.5 text-[10px] font-medium transition-colors"
                                style={{ borderColor: C.outline, color: copiedIdx === i ? C.accent : C.muted }}
                              >
                                <CopyIcon />
                                {copiedIdx === i ? 'Copied' : 'Copy'}
                              </button>
                            </span>
                          </div>
                          {m.traceSummary && (
                            <p className="mt-1.5 pl-1 text-[11px]" style={{ color: C.muted }}>
                              <span style={{ color: C.accent }}><GlassIcon name="circle-check" size={12} tile={18} /></span> {m.traceSummary}
                            </p>
                          )}
                          {m.sources && m.sources.length > 0 && <SourceCards sources={m.sources} />}
                          {m.clarifyOptions && (
                            <div className="mt-2">
                              <ClarifyChips clarify={m.clarifyOptions} onPick={(label) => sendRef.current(label)} />
                            </div>
                          )}
                        </div>
                      </div>
                    </div>
                  )
                )}

              {isStreaming && (trace.length > 0 || phase !== null) && (
                <SearchTracePanel steps={trace} phase={phase} />
              )}

              {isStreaming && trace.length > 0 && liveSources.length > 0 && (
                <SourceCards sources={liveSources} />
              )}

              {isStreaming && clarify && (
                <ClarifyChips clarify={clarify} onPick={(label) => sendRef.current(label)} />
              )}

              {reasoningText && (
                <div className="flex justify-start">
                  <div
                    className="w-full max-w-[92%] overflow-hidden rounded-2xl"
                    style={{ border: `1px solid ${C.outline}`, background: C.container }}
                  >
                    <button
                      onClick={() => setReasoningOpen((o) => !o)}
                      aria-expanded={reasoningOpen}
                      className="flex w-full items-center gap-2 px-4 py-2.5 text-left transition-colors hover:opacity-80"
                    >
                      <svg
                        width="12"
                        height="12"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        strokeWidth="2"
                        strokeLinecap="round"
                        strokeLinejoin="round"
                        className={`shrink-0 transition-transform duration-200 ${reasoningOpen ? 'rotate-90' : ''}`}
                        style={{ color: C.muted }}
                        aria-hidden="true"
                      >
                        <path d="m9 18 6-6-6-6" />
                      </svg>
                      <span className="text-xs font-medium" style={{ color: C.muted }}>
                        {reasoningStart && reasoningEnd
                          ? `Thought for ${((reasoningEnd - reasoningStart) / 1000).toFixed(1)}s`
                          : 'Thinking…'}
                      </span>
                    </button>
                    {reasoningOpen && (
                      <div
                        className="max-h-64 overflow-y-auto whitespace-pre-wrap px-4 pb-3 text-xs leading-relaxed"
                        style={{ color: C.muted, opacity: 0.9 }}
                      >
                        {reasoningText}
                      </div>
                    )}
                  </div>
                </div>
              )}

              {streamText && (
                <div className="flex items-start gap-2" data-testid="assistant-streaming-row">
                  <div className="mt-2.5 shrink-0">
                    <AssistantAvatar dark={dark} working />
                  </div>
                  <div className="min-w-0 flex-1">
                    <div
                      className="w-fit max-w-[92%] rounded-2xl rounded-bl-md px-4 py-3 text-sm leading-relaxed whitespace-pre-wrap"
                      style={{ background: C.raised, color: C.text, border: `1px solid ${C.outline}` }}
                    >
                      <MessageContent
                        text={streamText}
                        dark={dark}
                        streaming
                        onPrompt={(prompt) => sendRef.current(prompt)}
                      />
                      <span
                        className="ml-0.5 inline-block h-4 w-0.5 animate-pulse align-middle"
                        style={{ background: C.accent }}
                      />
                    </div>
                  </div>
                </div>
              )}

              {isStreaming && !streamText && (
                <div className="flex items-center gap-2" data-testid="assistant-streaming-row">
                  <AssistantAvatar dark={dark} working />
                  <div className="h-2 w-40 animate-pulse rounded-full" style={{ background: AURORA }} />
                </div>
              )}

              {error && (
                <div
                  className="rounded-xl border px-4 py-3 text-sm"
                  style={{
                    borderColor: C.danger,
                    color: C.danger,
                    background: 'rgba(229,72,77,0.06)',
                  }}
                  role="alert"
                >
                  {error}
                </div>
              )}
            </div>

            {/* Composer — FLASH MODE (Phase 3): [+] sheet, mode chip, pending attachments */}
            <div data-testid="chat-composer" className="border-t p-4" style={{ borderColor: C.outline }}>
              {/* Pending attachments (uploaded through the sheet's Attach row). */}
              {pendingAttachments.length > 0 && (
                <div className="mb-2 flex flex-wrap gap-1.5 pl-1">
                  {pendingAttachments.map((a) => (
                    <span
                      key={a.id}
                      className="inline-flex max-w-full items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11px]"
                      style={{ borderColor: C.outline, color: a.uploading ? C.muted : C.text, background: C.raised }}
                    >
                      {attachmentKindLabel(a.kind)} <span className="truncate">{a.displayName}</span>
                      {a.uploading ? (
                        <span className="animate-pulse" style={{ color: C.accent }}>···</span>
                      ) : (
                        <button
                          onClick={() => setPendingAttachments((prev) => prev.filter((x) => x.id !== a.id))}
                          aria-label={`Remove ${a.displayName}`}
                          className="gs-reflective-control ml-0.5 inline-flex h-7 w-7 shrink-0 items-center justify-center transition-transform active:scale-90"
                          style={{ color: C.muted, '--gs-overlay-base': C.raised } as CSSProperties}
                        >
                          <GlassIcon name="x" size={12} bare />
                        </button>
                      )}
                    </span>
                  ))}
                </div>
              )}

              <div
                className="flex items-center gap-2 rounded-full border px-4 py-2"
                style={{ background: C.container, borderColor: C.outline }}
              >
                {/* [+] — opens the mode/attach/web sheet (popover on web). */}
                <button
                  onClick={() => setSheetOpen((v) => !v)}
                  aria-expanded={sheetOpen}
                  aria-label="Open options sheet — mode, attachments and web"
                  className="gs-reflective-control flex h-8 w-8 shrink-0 items-center justify-center rounded-full text-base leading-none transition-all active:scale-90"
                  style={{
                    color: sheetOpen || mode !== 'flash' ? C.accent : C.muted,
                  }}
                >
                  +
                </button>
                {/* FLASH-MODE BUG 2 — the mode chip lives INSIDE the composer
                    row, LEFT of the input (Kimi's pattern); tapping it opens
                    the sheet. Flash — the silent default — shows nothing. */}
                {mode !== 'flash' && (
                  <button
                    onClick={() => setSheetOpen(true)}
                    aria-label={`Mode: ${mode}. Open options sheet`}
                    className="gs-reflective-control inline-flex h-8 shrink-0 items-center gap-1 rounded-full px-2.5 text-[11px] font-medium transition-all active:scale-95"
                    style={{
                      color: mode === 'thinking' ? C.accent : C.muted,
                      '--gs-overlay-base': C.raised,
                    } as CSSProperties}
                  >
                    {mode === 'thinking' ? 'Thinking' : 'Auto'} ▾
                  </button>
                )}
                <input
                  value={draft}
                  onChange={(e) => setDraft(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' && !e.shiftKey) {
                      e.preventDefault()
                      send()
                    }
                  }}
                  placeholder={activeAssistant ? `Message ${activeAssistant.name}…` : 'Ask anything…'}
                  className="min-w-0 flex-1 bg-transparent text-sm outline-none"
                  style={{ color: C.text }}
                  aria-label="Message GS AI"
                />
                <ComposerMetalFx>
                  <button
                    type="button"
                    onClick={() => send()}
                    disabled={(!draft.trim() && pendingAttachments.length === 0) || isStreaming || pendingAttachments.some((a) => a.uploading)}
                    aria-label="Send"
                    className="grid h-9 w-9 shrink-0 place-items-center rounded-full border border-white/70 shadow-sm transition-all active:scale-95 disabled:cursor-not-allowed disabled:opacity-40"
                    style={{ background: C.accent, color: 'var(--chat-on-accent)' }}
                  >
                    <GlassIcon name="arrow-up" size={18} bare />
                  </button>
                </ComposerMetalFx>
              </div>

              {/* The sheet — anchored popover (web/desktop; mobile renders it
                  as a bottom sheet via the same panel). */}
              {sheetOpen && (
                <div className="relative z-20">
                  <div
                    className="gs-reflective-overlay mt-2 rounded-2xl p-4"
                    style={{ '--gs-overlay-base': C.surface } as CSSProperties}
                    role="dialog"
                    aria-label="Composer options"
                  >
                    {/* Attach — FIRST (BUG 2: ChatGPT/Kimi put attach on top,
                        behavioral modes at the bottom). */}
                    <p className="mb-2 text-[11px] font-semibold uppercase tracking-wider" style={{ color: C.muted }}>
                      Attach
                    </p>
                    <div className="flex flex-wrap gap-2">
                      <button
                        onClick={() => fileInputRef.current?.click()}
                        className="gs-reflective-control rounded-full px-3 py-1.5 text-xs font-medium transition-all active:scale-95"
                        style={{ color: C.text, '--gs-overlay-base': C.raised } as CSSProperties}
                      >
                        File
                      </button>
                      <button
                        onClick={() => imageInputRef.current?.click()}
                        className="gs-reflective-control rounded-full px-3 py-1.5 text-xs font-medium transition-all active:scale-95"
                        style={{ color: C.text, '--gs-overlay-base': C.raised } as CSSProperties}
                      >
                        Image
                      </button>
                      <label
                        className="gs-reflective-control cursor-pointer rounded-full px-3 py-1.5 text-xs font-medium transition-all active:scale-95 sm:hidden"
                        style={{ color: C.text, '--gs-overlay-base': C.raised } as CSSProperties}
                      >
                        <GlassIcon name="camera" size={13} tile={20} /> Camera
                        <input
                          type="file"
                          accept="image/*"
                          capture="environment"
                          className="hidden"
                          onChange={(e) => {
                            void uploadFiles(e.target.files)
                            e.target.value = ''
                          }}
                        />
                      </label>
                    </div>
                    <input
                      ref={fileInputRef}
                      type="file"
                      multiple
                      className="hidden"
                      onChange={(e) => {
                        void uploadFiles(e.target.files)
                        e.target.value = ''
                      }}
                    />
                    <input
                      ref={imageInputRef}
                      type="file"
                      accept="image/*"
                      multiple
                      className="hidden"
                      onChange={(e) => {
                        void uploadFiles(e.target.files)
                        e.target.value = ''
                      }}
                    />

                    {/* Divider — attach (intent) above, mode (infrastructure) below. */}
                    <div className="my-4 h-px" style={{ background: C.outline }} />

                    {/* Mode — LAST. */}
                    <p className="mb-2 text-[11px] font-semibold uppercase tracking-wider" style={{ color: C.muted }}>
                      Mode
                    </p>
                    <div className="grid gap-1.5">
                      {(Object.keys(MODE_META) as Mode[]).map((m) => {
                        const active = mode === m
                        return (
                          <button
                            key={m}
                            onClick={() => changeMode(m)}
                            aria-pressed={active}
                            className="flex items-center gap-3 rounded-xl border px-3 py-2.5 text-left transition-all active:scale-[0.99]"
                            style={{
                              borderColor: active ? C.accent : C.outline,
                              background: active ? 'rgba(var(--chat-tint-rgb),0.08)' : 'transparent',
                            }}
                          >
                            <span
                              className="flex h-4 w-4 shrink-0 items-center justify-center rounded-full border"
                              style={{ borderColor: active ? C.accent : C.muted }}
                            >
                              {active && <span className="h-2 w-2 rounded-full" style={{ background: C.accent }} />}
                            </span>
                            <span className="min-w-0">
                              <span className="block text-sm font-medium" style={{ color: C.text }}>
                                {MODE_META[m].label}
                              </span>
                              <span className="block text-[11px]" style={{ color: C.muted }}>
                                {MODE_META[m].hint}
                                {m === 'thinking' ? ' · applies to this chat' : m === 'auto' ? ' · router decides' : ''}
                              </span>
                            </span>
                          </button>
                        )
                      })}
                    </div>

                    {/* Web — the deterministic backend gate owns search (§2:
                        the model and the client can never veto a forced
                        search), so this row is a live indicator, not a
                        client-side toggle. */}
                    <p className="mb-2 mt-4 text-[11px] font-semibold uppercase tracking-wider" style={{ color: C.muted }}>
                      Web
                    </p>
                    <div
                      className="flex items-center justify-between rounded-xl border px-3 py-2.5"
                      style={{ borderColor: C.outline }}
                    >
                      <span className="text-sm" style={{ color: C.text }}>
                        Web search
                      </span>
                      <span className="text-[11px]" style={{ color: C.muted }}>
                        Auto — the backend gate decides when to search
                      </span>
                    </div>
                  </div>
                </div>
              )}
            </div>
          </section>
        </div>

        {/* Assistants */}
        <section className="mt-10">
          <SectionHeader title="Assistant catalogue" hint="Prisma-backed · start one below" />
          <div className="gs-scroll mb-4 flex gap-2 overflow-x-auto pb-1">
            {categories.map((cat) => {
              const active = cat === category
              return (
                <button
                  key={cat}
                  onClick={() => setCategory(cat)}
                  aria-pressed={active}
                  className="shrink-0 rounded-full border px-3.5 py-1.5 text-xs font-medium transition-all active:scale-95"
                  style={{
                    borderColor: active ? C.accent : C.outline,
                    color: active ? C.accent : C.muted,
                    background: active ? 'rgba(var(--chat-tint-rgb),0.10)' : 'transparent',
                  }}
                >
                  {cat === 'all' ? 'All' : (CATEGORY_LABELS[cat] ?? cat)}
                </button>
              )
            })}
          </div>

          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {visibleAssistants.map((a) => (
              <div
                key={a.id}
                className="gs-card relative overflow-hidden rounded-2xl border p-4"
                style={{ background: C.surface, borderColor: C.outline }}
              >
                <div className="gs-hairline absolute inset-x-0 top-0 h-[2px]" style={{ background: AURORA }} />
                <div className="flex items-start gap-3">
                  <span
                    className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl font-serif text-sm font-semibold"
                    style={{ background: C.container, color: C.accent }}
                  >
                    {a.name.slice(0, 1)}
                  </span>
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-sm font-semibold">{a.name}</p>
                    <p className="text-[11px]" style={{ color: C.muted }}>
                      {CATEGORY_LABELS[a.category] ?? a.category} · {a.rating.toFixed(1)} · {fmtUses(a.uses)} uses
                    </p>
                  </div>
                  <button
                    onClick={() => toggleFavourite(a)}
                    aria-label={a.favourite ? `Unfavourite ${a.name}` : `Favourite ${a.name}`}
                    aria-pressed={a.favourite}
                    className="p-1 transition-transform active:scale-90"
                    style={{ color: a.favourite ? C.accent : C.muted }}
                  >
                    <StarIcon filled={a.favourite} />
                  </button>
                </div>
                <p className="mt-3 line-clamp-2 min-h-[2.5rem] text-xs leading-relaxed" style={{ color: C.muted }}>
                  {a.description}
                </p>
                {a.starters.length > 0 && (
                  <div className="mt-3 flex flex-wrap gap-1.5">
                    {a.starters.slice(0, 2).map((s) => (
                      <button
                        key={s}
                        onClick={() => startAssistantChat(a, s)}
                        className="max-w-full truncate rounded-full border px-2.5 py-1 text-[11px] transition-colors hover:border-[#FF9142]"
                        style={{ borderColor: C.outline, color: C.muted }}
                      >
                        {s}
                      </button>
                    ))}
                  </div>
                )}
                <button
                  onClick={() => startAssistantChat(a)}
                  disabled={startingChat === a.id || isStreaming}
                  className="mt-3 w-full rounded-xl border py-2 text-xs font-semibold transition-all active:scale-[0.98] disabled:opacity-50"
                  style={{ borderColor: C.accentDeep, color: C.accent, background: 'rgba(var(--chat-tint-rgb),0.07)' }}
                >
                  {startingChat === a.id ? 'Opening…' : 'Start chat'}
                </button>
              </div>
            ))}
            {assistants.length === 0 && (
              <p className="text-sm" style={{ color: C.muted }}>
                Catalogue loading…
              </p>
            )}
          </div>
        </section>
      </main>

      <footer className="mt-auto border-t px-6 py-5" style={{ borderColor: C.outline }}>
        <div
          className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-2 text-xs"
          style={{ color: C.muted }}
        >
          <span>© Grapsee Agency — The GS AI App</span>
          <span>Aeruo Kinetic · obsidian surfaces · aurora accent · one contract, two native clients</span>
        </div>
      </footer>
    </div>
  )
}

/* ---------- shared building blocks (unchanged design) ---------- */

function StatCard({ label, value, sub }: { label: string; value: string; sub?: string }) {
  return (
    <div
      className="rounded-2xl border p-4 transition-colors hover:border-[#FF9142]/40"
      style={{ background: C.surface, borderColor: C.outline }}
    >
      <p className="text-xs font-medium uppercase tracking-wider" style={{ color: C.muted }}>
        {label}
      </p>
      <p className="mt-1 font-serif text-2xl font-semibold" style={{ color: C.text }}>
        {value}
      </p>
      {sub && (
        <p className="mt-0.5 text-xs" style={{ color: C.muted }}>
          {sub}
        </p>
      )}
    </div>
  )
}

function SectionHeader({ title, hint }: { title: string; hint?: string }) {
  return (
    <div className="mb-3 flex items-baseline justify-between gap-3">
      <h3 className="font-serif text-lg font-semibold">{title}</h3>
      {hint && (
        <span className="text-xs" style={{ color: C.muted }}>
          {hint}
        </span>
      )}
    </div>
  )
}

function CopyIcon() {
  return (
    <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true">
      <rect x="9" y="9" width="12" height="12" rx="2" />
      <path d="M5 15V5a2 2 0 0 1 2-2h10" />
    </svg>
  )
}

function StarIcon({ filled }: { filled: boolean }) {
  return (
    <svg width="15" height="15" viewBox="0 0 24 24" fill={filled ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
      <path d="M12 2.5l2.9 6 6.6.9-4.8 4.6 1.2 6.5-5.9-3.2-5.9 3.2 1.2-6.5L2.5 9.4l6.6-.9z" strokeLinejoin="round" />
    </svg>
  )
}
