'use client';
import { useState, useEffect, useCallback, useRef } from 'react';
import { useRouter } from 'next/navigation';

/* ─── Types ─── */
interface Course { code: string; title: string; section: string; instructor: string; day: string; startTime: string; endTime: string; classroom: string; }
interface Stats { cpu: number; memory: number; netTx: number; netRx: number; clients: number; uptime: string; courseCount: number; history: { t: string; cpu: number; mem: number }[]; }
interface LogEntry { id: number; timestamp: string; level: string; message: string; }
interface Connection { id: number; ip: string; port: number; username: string; role: string; connected_at: string; bytes_sent: string; bytes_received: string; }
interface User { username: string; role: string; }

const tabs = ['Dashboard', 'Courses', 'Admin', 'Connections', 'Logs', 'Timetable'] as const;
type Tab = typeof tabs[number];

const DAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
const START_HOUR = 8;
const END_HOUR = 22;
const COURSE_COLORS = [
  'rgba(66,133,244,0.7)', 'rgba(234,67,53,0.7)', 'rgba(251,188,4,0.7)',
  'rgba(52,168,83,0.7)', 'rgba(171,71,188,0.7)', 'rgba(255,112,67,0.7)',
  'rgba(0,172,193,0.7)', 'rgba(124,179,66,0.7)',
];

function timeOverlaps(s1: string, e1: string, s2: string, e2: string): boolean {
  const parse = (t: string) => { const [h, m] = t.split(':').map(Number); return h * 60 + (m || 0); };
  return parse(s1) < parse(e2) && parse(s2) < parse(e1);
}

export default function DashboardPage() {
  const [tab, setTab] = useState<Tab>('Dashboard');
  const [stats, setStats] = useState<Stats | null>(null);
  const [courses, setCourses] = useState<Course[]>([]);
  const [logs, setLogs] = useState<LogEntry[]>([]);
  const [connections, setConnections] = useState<Connection[]>([]);
  const [queryType, setQueryType] = useState('all');
  const [queryParam, setQueryParam] = useState('');
  const [filterDay, setFilterDay] = useState('');
  const [filterTime, setFilterTime] = useState('');
  const [user, setUser] = useState<User>({ username: '', role: '' });

  // Timetable state: persists across tab switches, cleared on logout
  const [selectedCourses, setSelectedCourses] = useState<Course[]>([]);
  const timetableRef = useRef<HTMLDivElement>(null);

  const router = useRouter();

  const logout = async () => {
    setSelectedCourses([]); // Clear timetable on logout
    await fetch('/api/auth/login', { method: 'DELETE' });
    router.push('/login');
  };
  const fetchStats = useCallback(() => { fetch('/api/stats').then(r => r.json()).then(setStats).catch(() => {}); }, []);
  const fetchCourses = useCallback((type?: string, p1?: string, p2?: string) => {
    const params = new URLSearchParams();
    if (type && type !== 'all') { params.set('type', type); if (p1) params.set('param1', p1); if (p2) params.set('param2', p2); }
    fetch(`/api/courses?${params}`).then(r => r.json()).then(d => setCourses(d.courses || [])).catch(() => {});
  }, []);
  const fetchLogs = useCallback(() => { fetch('/api/logs').then(r => r.json()).then(d => setLogs(d.logs || [])).catch(() => {}); }, []);
  const fetchConns = useCallback(() => { fetch('/api/connections').then(r => r.json()).then(d => setConnections(d.connections || [])).catch(() => {}); }, []);

  useEffect(() => { fetchStats(); fetchCourses(); const i = setInterval(fetchStats, 3000); return () => clearInterval(i); }, [fetchStats, fetchCourses]);
  useEffect(() => { if (tab === 'Logs') fetchLogs(); if (tab === 'Connections') fetchConns(); }, [tab, fetchLogs, fetchConns]);
  useEffect(() => { fetch('/api/me').then(r => r.json()).then(d => { if (d.user) setUser(d.user); }).catch(() => {}); }, []);

  const search = () => {
    if (queryType === 'timeslot') {
      fetchCourses('timeslot', filterDay, filterTime);
    } else {
      fetchCourses(queryType, queryParam);
    }
  };

  const filteredCourses = courses.filter(c => {
    if (queryType === 'timeslot' && queryParam.length >= 2) {
      return c.code.toLowerCase().includes(queryParam.toLowerCase()) ||
             c.title.toLowerCase().includes(queryParam.toLowerCase());
    }
    if ((queryType === 'code' || queryType === 'instructor') && filterDay) {
      const dayMatch = c.day.toLowerCase().includes(filterDay.toLowerCase());
      const timeMatch = !filterTime || c.startTime.includes(filterTime);
      return dayMatch && timeMatch;
    }
    return true;
  });

  const addCourse = (c: Course) => {
    if (selectedCourses.some(sc => sc.code === c.code)) return;
    if (selectedCourses.some(sc => sc.day === c.day && timeOverlaps(sc.startTime, sc.endTime, c.startTime, c.endTime))) return;
    setSelectedCourses(prev => [...prev, c]);
  };

  const exportTimetable = () => {
    if (!timetableRef.current) return;
    const el = timetableRef.current;
    const canvas = document.createElement('canvas');
    const w = el.scrollWidth;
    const h = el.scrollHeight;
    const scale = 2;
    canvas.width = w * scale;
    canvas.height = h * scale;
    const ctx = canvas.getContext('2d')!;
    ctx.scale(scale, scale);
    ctx.fillStyle = '#fff';
    ctx.fillRect(0, 0, w, h);

    // Draw grid header
    const colW = 100;
    const timeW = 56;
    const rowH = 48;
    const headerH = 32;
    const startX = 16;
    const startY = 16;

    ctx.font = '13px sans-serif';
    ctx.fillStyle = '#333';
    ctx.textAlign = 'center';
    for (let d = 0; d < 5; d++) {
      ctx.fillText(DAYS[d], startX + timeW + d * colW + colW / 2, startY + headerH / 2 + 5);
    }

    // Time labels + grid lines
    for (let h2 = 0; h2 < END_HOUR - START_HOUR; h2++) {
      const y = startY + headerH + h2 * rowH;
      ctx.fillStyle = '#999';
      ctx.font = '11px sans-serif';
      ctx.textAlign = 'right';
      ctx.fillText(`${START_HOUR + h2}:00`, startX + timeW - 6, y + 14);

      ctx.strokeStyle = '#e5e7eb';
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(startX + timeW, y);
      ctx.lineTo(startX + timeW + 5 * colW, y);
      ctx.stroke();
    }

    // Course blocks
    selectedCourses.forEach((c, i) => {
      const colIdx = DAYS.findIndex(d => d === c.day);
      if (colIdx < 0) return;
      const [sh, sm] = c.startTime.split(':').map(Number);
      const [eh, em] = c.endTime.split(':').map(Number);
      const startRow = sh - START_HOUR;
      const endRow = (eh - START_HOUR) + (em > 0 ? 1 : 0);
      const span = endRow - startRow;
      if (span <= 0) return;

      const x = startX + timeW + colIdx * colW + 2;
      const y = startY + headerH + startRow * rowH + 1;
      ctx.fillStyle = COURSE_COLORS[i % COURSE_COLORS.length];
      ctx.fillRect(x, y, colW - 4, span * rowH - 2);

      ctx.fillStyle = '#1e1e1e';
      ctx.font = 'bold 11px sans-serif';
      ctx.textAlign = 'left';
      ctx.fillText(`${c.code} (${c.section})`, x + 4, y + 14);
      ctx.font = '10px sans-serif';
      ctx.fillText(c.classroom, x + 4, y + 28);
    });

    const link = document.createElement('a');
    link.download = 'MyTimetable.png';
    link.href = canvas.toDataURL('image/png');
    link.click();
  };

  return (
    <div className="flex h-screen">
      <aside className="w-56 bg-slate-900 text-white flex flex-col">
        <div className="p-4 border-b border-slate-700">
          <h2 className="font-bold text-lg">DCN Server</h2>
          <p className="text-slate-400 text-xs mt-1">Timetable System</p>
        </div>
        <nav className="flex-1 p-2">
          {tabs.map(t => (
            <button key={t} onClick={() => setTab(t)}
              className={`w-full text-left px-4 py-2.5 rounded-lg mb-1 text-sm transition ${tab === t ? 'bg-blue-600 text-white' : 'text-slate-300 hover:bg-slate-800'}`}>
              {t}
            </button>
          ))}
          {user.role === 'admin' ? null : <p className="text-xs text-slate-500 mt-4 px-4">Admin tab requires admin role</p>}
        </nav>
        <div className="p-4 border-t border-slate-700">
          <div className="text-sm mb-2"><span className="text-slate-400">User:</span> {user.username}</div>
          <div className="text-xs text-slate-400 mb-3">Role: {user.role}</div>
          <button onClick={logout} className="w-full text-sm bg-red-600/20 text-red-400 py-2 rounded hover:bg-red-600/30 transition">Logout</button>
        </div>
      </aside>

      <main className="flex-1 overflow-auto p-6 bg-gray-50">
        {tab === 'Dashboard' && stats && <DashboardTab stats={stats} />}
        {tab === 'Courses' && <CoursesTab courses={filteredCourses} queryType={queryType} setQueryType={setQueryType} queryParam={queryParam} setQueryParam={setQueryParam} filterDay={filterDay} setFilterDay={setFilterDay} filterTime={filterTime} setFilterTime={setFilterTime} onSearch={search} selectedCourses={selectedCourses} onAddCourse={addCourse} onJump={async (codes: string) => {
          setTab('Courses');
          setQueryType('code');
          setQueryParam(codes);
          // Fetch each code and combine
          const allCourses: Course[] = [];
          for (const raw of codes.split(',')) {
            const code = raw.trim();
            if (!code) continue;
            const res = await fetch(`/api/courses?type=code&param1=${encodeURIComponent(code)}`);
            const d = await res.json();
            if (d.courses) allCourses.push(...d.courses);
          }
          // Deduplicate
          const seen = new Set<string>();
          const unique = allCourses.filter(c => { const k = c.code + c.section; if (seen.has(k)) return false; seen.add(k); return true; });
          setCourses(unique);
        }} />}
        {tab === 'Timetable' && <TimetableTab courses={selectedCourses} timetableRef={timetableRef} onExport={exportTimetable} onClear={() => setSelectedCourses([])} onReturn={() => setTab('Courses')} />}
        {tab === 'Admin' && user.role === 'admin' && <AdminTab onRefresh={() => fetchCourses()} />}
        {tab === 'Connections' && <ConnectionsTab connections={connections} />}
        {tab === 'Logs' && <LogsTab logs={logs} />}
      </main>
    </div>
  );
}

/* ─── Courses Tab ─── */
function CoursesTab({ courses, queryType, setQueryType, queryParam, setQueryParam, filterDay, setFilterDay, filterTime, setFilterTime, onSearch, selectedCourses, onAddCourse, onJump }: any) {
  const showFilters = queryType !== 'all';
  const isTimeSlot = queryType === 'timeslot';

  const getBtnState = (c: Course) => {
    if (selectedCourses.some((sc: Course) => sc.code === c.code)) return { text: 'Selected', disabled: true, style: 'grey', jump: '' };
    if (selectedCourses.some((sc: Course) => sc.day === c.day && timeOverlaps(sc.startTime, sc.endTime, c.startTime, c.endTime)))
      return { text: 'Time Clash', disabled: true, style: 'grey', jump: '' };
    // mustnot: forbidden course already selected (any comma-separated code present)
    if (c.mustnot && c.mustnot.split(',').some((m: string) => m.trim() && selectedCourses.some((sc: Course) => sc.code === m.trim())))
      return { text: 'Course Clash', disabled: false, style: 'red', jump: c.mustnot };
    // must: prerequisite not yet selected (any comma-separated code missing)
    if (c.must && c.must.split(',').some((m: string) => m.trim() && !selectedCourses.some((sc: Course) => sc.code === m.trim())))
      return { text: 'Course Requirement', disabled: false, style: 'yellow', jump: c.must };
    return { text: 'Add to Timetable', disabled: false, style: 'green', jump: '' };
  };

  return (
    <div>
      <h1 className="text-2xl font-bold text-gray-800 mb-6">Course Query</h1>
      <div className="bg-white rounded-xl p-4 shadow-sm border mb-4">
        <div className="flex gap-3 items-end flex-wrap">
          <div><label className="block text-xs text-gray-500 mb-1">Search By</label>
            <select value={queryType} onChange={e => setQueryType(e.target.value)} className="border rounded-lg px-3 py-2 text-sm">
              <option value="all">All Courses</option><option value="code">Course Code</option>
              <option value="instructor">Instructor</option><option value="timeslot">Time Slot</option>
            </select>
          </div>
          {showFilters && <div className="flex-1 min-w-[200px]"><label className="block text-xs text-gray-500 mb-1">
            {isTimeSlot ? 'Filter by Course Name (optional)' : queryType === 'instructor' ? 'Instructor Name' : 'Course Code / Name'}
          </label>
            <input value={queryParam} onChange={e => setQueryParam(e.target.value)}
              placeholder={isTimeSlot ? 'Filter by name or code...' : 'Type to search...'}
              className="w-full border rounded-lg px-3 py-2 text-sm" />
          </div>}
          {isTimeSlot && <div><label className="block text-xs text-gray-500 mb-1">Day</label>
            <input value={filterDay} onChange={e => setFilterDay(e.target.value)} placeholder="e.g. Mon"
              className="border rounded-lg px-3 py-2 text-sm w-28" />
          </div>}
          {isTimeSlot && <div><label className="block text-xs text-gray-500 mb-1">Time</label>
            <input value={filterTime} onChange={e => setFilterTime(e.target.value)} placeholder="e.g. 10:00"
              className="border rounded-lg px-3 py-2 text-sm w-28" />
          </div>}
          <button onClick={onSearch} className="bg-blue-600 text-white px-5 py-2 rounded-lg text-sm hover:bg-blue-700">Search</button>
        </div>
      </div>
      <div className="bg-white rounded-xl shadow-sm border overflow-auto">
        <table className="w-full text-sm">
          <thead className="bg-gray-50 border-b"><tr>
            {['Code','Title','Sec','Instructor','Time','Room',''].map(h => <th key={h} className="px-4 py-3 text-left text-gray-500 font-medium">{h}</th>)}
          </tr></thead>
          <tbody>{courses.map((c: Course, i: number) => {
            const btn = getBtnState(c);
            return (
              <tr key={i} className="border-b hover:bg-gray-50">
                <td className="px-4 py-2 font-mono text-blue-600">{c.code}</td>
                <td className="px-4 py-2">{c.title}</td>
                <td className="px-4 py-2">{c.section}</td>
                <td className="px-4 py-2">{c.instructor}</td>
                <td className="px-4 py-2">{c.day} {c.startTime}-{c.endTime}</td>
                <td className="px-4 py-2">{c.classroom}</td>
                <td className="px-4 py-2">
                  <button onClick={() => btn.jump ? onJump(btn.jump) : onAddCourse(c)} disabled={btn.disabled}
                    className={`px-3 py-1 rounded text-xs ${
                      btn.style === 'grey' ? 'bg-gray-200 text-gray-400 cursor-not-allowed' :
                      btn.style === 'yellow' ? 'bg-yellow-400 text-black hover:bg-yellow-500' :
                      btn.style === 'red' ? 'bg-red-500 text-white hover:bg-red-600' :
                      'bg-green-500 text-white hover:bg-green-600'}`}>
                    {btn.text}
                  </button>
                </td>
              </tr>);
          })}</tbody>
        </table>
        {courses.length === 0 && <p className="text-center text-gray-400 py-8">No courses found</p>}
      </div>
    </div>
  );
}

/* ─── Timetable Tab ─── */
function TimetableTab({ courses, timetableRef, onExport, onClear, onReturn }: { courses: Course[]; timetableRef: React.RefObject<HTMLDivElement | null>; onExport: () => void; onClear: () => void; onReturn: () => void }) {
  return (
    <div>
      <div className="flex items-center justify-between mb-6">
        <h1 className="text-2xl font-bold text-gray-800">My Timetable</h1>
        <div className="flex gap-3">
          <button onClick={onClear} className="px-4 py-2 rounded-lg text-sm border border-gray-300 hover:bg-gray-50">Clear</button>
          <button onClick={onExport} className="bg-blue-600 text-white px-5 py-2 rounded-lg text-sm hover:bg-blue-700">Export as Image</button>
          <button onClick={onReturn} className="px-4 py-2 rounded-lg text-sm border border-gray-300 hover:bg-gray-50">Return to View Classes</button>
        </div>
      </div>

      {courses.length === 0 ? (
        <div className="bg-white rounded-xl p-12 shadow-sm border text-center text-gray-400">
          No courses selected. Go to the Courses tab to add courses.
        </div>
      ) : (
        <div className="bg-white rounded-xl shadow-sm border overflow-auto">
          <div ref={timetableRef} className="p-4">
            <table className="w-full border-collapse" style={{ minWidth: 600 }}>
              <thead>
                <tr>
                  <th className="border-b border-r border-gray-200 px-2 py-2 text-sm text-gray-500 w-16"></th>
                  {DAYS.map(d => (
                    <th key={d} className="border-b border-r border-gray-200 px-2 py-2 text-sm font-semibold text-gray-700 text-center">{d}</th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {Array.from({ length: END_HOUR - START_HOUR }, (_, h) => {
                  const hour = START_HOUR + h;
                  return (
                    <tr key={hour} style={{ height: 48 }}>
                      <td className="border-b border-r border-gray-200 text-right pr-2 text-xs text-gray-400 align-top pt-1">
                        {hour}:00
                      </td>
                      {DAYS.map((day, di) => {
                        const slotCourses = courses.filter(c => {
                          if (c.day !== day) return false;
                          const [sh] = c.startTime.split(':').map(Number);
                          const [eh, em] = c.endTime.split(':').map(Number);
                          const startRow = sh - START_HOUR;
                          const endRow = (eh - START_HOUR) + (em > 0 ? 1 : 0);
                          return h >= startRow && h < endRow;
                        });
                        if (slotCourses.length === 0) {
                          return <td key={di} className="border-b border-r border-gray-200"></td>;
                        }
                        const c = slotCourses[0];
                        const ci = courses.indexOf(c);
                        const [sh] = c.startTime.split(':').map(Number);
                        const [eh, em] = c.endTime.split(':').map(Number);
                        const span = (eh - sh) + (em > 0 ? 1 : 0);
                        return (
                          <td key={di} rowSpan={h === sh - START_HOUR ? span : undefined}
                              className={`border-b border-r border-gray-200 ${h !== sh - START_HOUR ? 'hidden' : ''}`}>
                            {h === sh - START_HOUR && (
                              <div className="rounded p-1 h-full text-xs" style={{ backgroundColor: COURSE_COLORS[ci % COURSE_COLORS.length], minHeight: span * 48 - 8 }}>
                                <div className="font-bold">{c.code} ({c.section})</div>
                                <div className="text-gray-700">{c.classroom}</div>
                              </div>
                            )}
                          </td>
                        );
                      })}
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </div>
      )}
    </div>
  );
}

/* ─── Dashboard Tab ─── */
function DashboardTab({ stats }: { stats: Stats }) {
  return (
    <div>
      <h1 className="text-2xl font-bold text-gray-800 mb-6">System Dashboard</h1>
      <div className="grid grid-cols-4 gap-4 mb-6">
        {[
          { label: 'CPU Usage', value: `${stats.cpu.toFixed(1)}%`, color: 'bg-blue-500', pct: stats.cpu },
          { label: 'Memory', value: `${stats.memory.toFixed(1)}%`, color: 'bg-orange-500', pct: stats.memory },
          { label: 'TCP Clients', value: stats.clients.toString(), color: 'bg-green-500', pct: Math.min(stats.clients * 10, 100) },
          { label: 'Courses', value: stats.courseCount.toString(), color: 'bg-purple-500', pct: Math.min(stats.courseCount * 2, 100) },
        ].map(c => (
          <div key={c.label} className="bg-white rounded-xl p-5 shadow-sm border">
            <p className="text-sm text-gray-500 mb-1">{c.label}</p>
            <p className="text-2xl font-bold text-gray-800">{c.value}</p>
            <div className="w-full bg-gray-200 rounded-full h-2 mt-3"><div className={`${c.color} h-2 rounded-full transition-all`} style={{ width: `${c.pct}%` }} /></div>
          </div>
        ))}
      </div>
      <div className="grid grid-cols-2 gap-4">
        <div className="bg-white rounded-xl p-5 shadow-sm border">
          <h3 className="font-semibold text-gray-700 mb-3">Network I/O</h3>
          <div className="space-y-2 text-sm">
            <div className="flex justify-between"><span className="text-gray-500">TX Total:</span><span className="font-mono">{stats.netTx.toLocaleString()} B</span></div>
            <div className="flex justify-between"><span className="text-gray-500">RX Total:</span><span className="font-mono">{stats.netRx.toLocaleString()} B</span></div>
          </div>
        </div>
        <div className="bg-white rounded-xl p-5 shadow-sm border">
          <h3 className="font-semibold text-gray-700 mb-3">Server Info</h3>
          <div className="space-y-2 text-sm">
            <div className="flex justify-between"><span className="text-gray-500">Uptime:</span><span className="font-mono">{stats.uptime}</span></div>
            <div className="flex justify-between"><span className="text-gray-500">Web Port:</span><span className="font-mono">50000</span></div>
            <div className="flex justify-between"><span className="text-gray-500">TCP Port:</span><span className="font-mono">50001</span></div>
          </div>
        </div>
      </div>
    </div>
  );
}

/* ─── Admin Tab ─── */
function AdminTab({ onRefresh }: { onRefresh: () => void }) {
  const [form, setForm] = useState<Partial<Course>>({ code: '', title: '', section: '', instructor: '', day: '', startTime: '', endTime: '', classroom: '' });
  const [delCode, setDelCode] = useState(''); const [delSection, setDelSection] = useState('');
  const [msg, setMsg] = useState('');

  const add = async () => {
    const res = await fetch('/api/courses', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(form) });
    const d = await res.json(); setMsg(d.ok ? 'Added!' : d.error); if (d.ok) { onRefresh(); setForm({ code: '', title: '', section: '', instructor: '', day: '', startTime: '', endTime: '', classroom: '' }); }
  };
  const del = async () => {
    const res = await fetch(`/api/courses?code=${encodeURIComponent(delCode)}&section=${encodeURIComponent(delSection)}`, { method: 'DELETE' });
    const d = await res.json(); setMsg(d.ok ? 'Deleted!' : d.error); if (d.ok) { onRefresh(); setDelCode(''); setDelSection(''); }
  };

  return (
    <div>
      <h1 className="text-2xl font-bold text-gray-800 mb-6">Admin Panel</h1>
      {msg && <div className="mb-4 p-3 bg-blue-50 text-blue-700 rounded-lg text-sm">{msg}</div>}
      <div className="grid grid-cols-2 gap-6">
        <div className="bg-white rounded-xl p-5 shadow-sm border">
          <h3 className="font-semibold text-gray-700 mb-4">Add Course</h3>
          <div className="grid grid-cols-2 gap-3">
            {Object.entries(form).map(([k, v]) => (
              <div key={k}><label className="block text-xs text-gray-500 mb-1">{k}</label>
                <input value={v} onChange={e => setForm({ ...form, [k]: e.target.value })}
                  className="w-full border rounded px-3 py-1.5 text-sm" /></div>
            ))}
          </div>
          <button onClick={add} className="mt-4 bg-green-600 text-white px-5 py-2 rounded-lg text-sm hover:bg-green-700">Add Course</button>
        </div>
        <div className="bg-white rounded-xl p-5 shadow-sm border">
          <h3 className="font-semibold text-gray-700 mb-4">Delete Course</h3>
          <div className="space-y-3">
            <div><label className="block text-xs text-gray-500 mb-1">Course Code</label>
              <input value={delCode} onChange={e => setDelCode(e.target.value)} className="w-full border rounded px-3 py-1.5 text-sm" /></div>
            <div><label className="block text-xs text-gray-500 mb-1">Section</label>
              <input value={delSection} onChange={e => setDelSection(e.target.value)} className="w-full border rounded px-3 py-1.5 text-sm" /></div>
          </div>
          <button onClick={del} className="mt-4 bg-red-600 text-white px-5 py-2 rounded-lg text-sm hover:bg-red-700">Delete Course</button>
        </div>
      </div>
    </div>
  );
}

/* ─── Connections Tab ─── */
function ConnectionsTab({ connections }: { connections: Connection[] }) {
  return (
    <div>
      <h1 className="text-2xl font-bold text-gray-800 mb-6">TCP Connections</h1>
      <div className="bg-white rounded-xl shadow-sm border overflow-auto">
        <table className="w-full text-sm">
          <thead className="bg-gray-50 border-b"><tr>
            {['IP','Port','Username','Role','Connected','TX','RX'].map(h => <th key={h} className="px-4 py-3 text-left text-gray-500 font-medium">{h}</th>)}
          </tr></thead>
          <tbody>{connections.map(c => (
            <tr key={c.id} className="border-b hover:bg-gray-50">
              <td className="px-4 py-2 font-mono">{c.ip}</td>
              <td className="px-4 py-2">{c.port}</td>
              <td className="px-4 py-2">{c.username || '-'}</td>
              <td className="px-4 py-2"><span className={`px-2 py-0.5 rounded text-xs ${c.role === 'admin' ? 'bg-purple-100 text-purple-700' : 'bg-blue-100 text-blue-700'}`}>{c.role || '-'}</span></td>
              <td className="px-4 py-2">{c.connected_at}</td>
              <td className="px-4 py-2 font-mono">{parseInt(c.bytes_sent).toLocaleString()}</td>
              <td className="px-4 py-2 font-mono">{parseInt(c.bytes_received).toLocaleString()}</td>
            </tr>))}</tbody>
        </table>
        {connections.length === 0 && <p className="text-center text-gray-400 py-8">No active TCP connections</p>}
      </div>
    </div>
  );
}

/* ─── Logs Tab ─── */
function LogsTab({ logs }: { logs: LogEntry[] }) {
  return (
    <div>
      <h1 className="text-2xl font-bold text-gray-800 mb-6">Server Logs</h1>
      <div className="bg-white rounded-xl shadow-sm border overflow-auto">
        <table className="w-full text-sm">
          <thead className="bg-gray-50 border-b"><tr>
            {['Time','Level','Message'].map(h => <th key={h} className="px-4 py-3 text-left text-gray-500 font-medium">{h}</th>)}
          </tr></thead>
          <tbody>{logs.map(l => (
            <tr key={l.id} className="border-b hover:bg-gray-50">
              <td className="px-4 py-2 font-mono text-gray-500 whitespace-nowrap">{l.timestamp?.replace('T', ' ').replace('Z', '').substring(0, 19)}</td>
              <td className="px-4 py-2"><span className={`px-2 py-0.5 rounded text-xs ${l.level === 'ERROR' ? 'bg-red-100 text-red-700' : l.level === 'WARN' ? 'bg-orange-100 text-orange-700' : 'bg-green-100 text-green-700'}`}>{l.level}</span></td>
              <td className="px-4 py-2">{l.message}</td>
            </tr>))}</tbody>
        </table>
        {logs.length === 0 && <p className="text-center text-gray-400 py-8">No logs</p>}
      </div>
    </div>
  );
}
