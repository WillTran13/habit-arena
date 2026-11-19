/**
 * Habit Arena - Client Application
 * Handles match timers, outcomes, victory animations, and real-time state.
 */

let appState = null;
let codexData = null;
let activeMatch = null;
let matchTimerInterval = null;
let currentOutcomeChoice = 'progress';

// Geometric Crest SVGs for Ranks
const CREST_SVGS = {
  Iron: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,15 80,35 80,75 50,92 20,75 20,35" fill="#242B35" stroke="#5A6578" stroke-width="3"/>
    <polygon points="50,26 70,40 70,70 50,82 30,70 30,40" fill="#181D26" stroke="#434D5E" stroke-width="2"/>
    <line x1="50" y1="26" x2="50" y2="82" stroke="#5A6578" stroke-width="2"/>
  </svg>`,
  Bronze: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,12 85,32 85,78 50,95 15,78 15,32" fill="#382218" stroke="#8C5238" stroke-width="3"/>
    <polygon points="50,24 74,38 74,72 50,85 26,72 26,38" fill="#24140E" stroke="#B87352" stroke-width="2"/>
    <polygon points="50,35 62,45 62,65 50,73 38,65 38,45" fill="#8C5238"/>
  </svg>`,
  Silver: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,10 88,30 88,80 50,98 12,80 12,30" fill="#2E3A46" stroke="#A8B8C8" stroke-width="3"/>
    <polygon points="50,22 76,37 76,73 50,87 24,73 24,37" fill="#1C242C" stroke="#D1DCE5" stroke-width="2"/>
    <path d="M50 22 L76 73 L24 73 Z" fill="none" stroke="#A8B8C8" stroke-width="1.5"/>
  </svg>`,
  Gold: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,8 90,28 90,82 50,100 10,82 10,28" fill="#3D3014" stroke="#D4AF37" stroke-width="3"/>
    <polygon points="50,20 78,36 78,75 50,90 22,75 22,36" fill="#261E0A" stroke="#F5D77F" stroke-width="2"/>
    <polygon points="50,30 65,42 65,68 50,78 35,68 35,42" fill="#D4AF37"/>
    <circle cx="50" cy="55" r="5" fill="#FFF"/>
  </svg>`,
  Platinum: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,6 92,26 92,84 50,100 8,84 8,26" fill="#1E3838" stroke="#48C9B0" stroke-width="3"/>
    <polygon points="50,18 80,34 80,76 50,92 20,76 20,34" fill="#122424" stroke="#76D7C4" stroke-width="2"/>
    <line x1="50" y1="18" x2="50" y2="92" stroke="#48C9B0" stroke-width="2"/>
    <line x1="20" y1="55" x2="80" y2="55" stroke="#48C9B0" stroke-width="2"/>
  </svg>`,
  Emerald: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,5 94,25 94,85 50,100 6,85 6,25" fill="#143D2A" stroke="#2ECC71" stroke-width="3"/>
    <polygon points="50,16 82,33 82,78 50,93 18,78 18,33" fill="#0D261A" stroke="#58D68D" stroke-width="2"/>
    <polygon points="50,28 68,40 68,70 50,82 32,70 32,40" fill="#2ECC71"/>
  </svg>`,
  Diamond: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,4 95,25 95,85 50,100 5,85 5,25" fill="#182A45" stroke="#5DADE2" stroke-width="3"/>
    <polygon points="50,14 84,32 84,79 50,95 16,79 16,32" fill="#0E1B2E" stroke="#85C1E9" stroke-width="2.5"/>
    <polygon points="50,26 72,42 72,69 50,82 28,69 28,42" fill="#3498DB"/>
    <polygon points="50,38 60,48 60,63 50,70 40,63 40,48" fill="#FFF"/>
  </svg>`,
  Master: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,3 96,24 96,86 50,100 4,86 4,24" fill="#311847" stroke="#9B59B6" stroke-width="3.5"/>
    <polygon points="50,12 85,30 85,80 50,95 15,80 15,30" fill="#1E0E2C" stroke="#C39BD3" stroke-width="2"/>
    <polygon points="50,24 74,40 74,70 50,84 26,70 26,40" fill="#8E44AD"/>
  </svg>`,
  Grandmaster: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,2 98,24 98,87 50,100 2,87 2,24" fill="#4A1618" stroke="#E74C3C" stroke-width="3.5"/>
    <polygon points="50,10 86,28 86,81 50,96 14,81 14,28" fill="#2E0C0E" stroke="#F1948A" stroke-width="2.5"/>
    <polygon points="50,22 75,38 75,72 50,86 25,72 25,38" fill="#C0392B"/>
    <polygon points="50,34 62,46 62,64 50,72 38,64 38,46" fill="#F39C12"/>
  </svg>`,
  Challenger: `<svg viewBox="0 0 100 100" class="w-full h-full drop-shadow">
    <polygon points="50,1 99,23 99,88 50,100 1,88 1,23" fill="#263A4D" stroke="#F1C40F" stroke-width="4"/>
    <polygon points="50,8 88,27 88,82 50,97 12,82 12,27" fill="#17232F" stroke="#3498DB" stroke-width="3"/>
    <polygon points="50,18 78,36 78,74 50,88 22,74 22,36" fill="#F39C12"/>
    <polygon points="50,30 65,42 65,68 50,78 35,68 35,42" fill="#E67E22"/>
    <polygon points="50,42 56,48 56,60 50,65 44,60 44,48" fill="#FFF"/>
  </svg>`
};

// Initialize App
document.addEventListener('DOMContentLoaded', () => {
  fetchState();
  setupKeyboardShortcuts();
});

async function fetchState() {
  try {
    const res = await fetch('/api/state');
    if (!res.ok) throw new Error('State fetch failed');
    appState = await res.json();
    renderApp();
  } catch (err) {
    console.error('Failed to load state:', err);
  }
}

function renderApp() {
  if (!appState) return;

  // 1. Season Header
  const seasonEl = document.getElementById('header-season');
  if (seasonEl) {
    seasonEl.textContent = `Season ${appState.season.number}: ${appState.season.theme}`;
  }

  // 2. Global Streaks & Shields
  const dailyStreakEl = document.getElementById('header-daily-streak');
  if (dailyStreakEl) {
    dailyStreakEl.textContent = `${appState.daily_streak.current}`;
  }

  const shieldsEl = document.getElementById('header-shields');
  if (shieldsEl) {
    shieldsEl.textContent = `${appState.daily_streak.shields_available}/3`;
  }

  // 3. Balance Meter (70/30 Rule)
  const balanceBadge = document.getElementById('balance-badge');
  const lpBar = document.getElementById('balance-lp-bar');
  const cpBar = document.getElementById('balance-cp-bar');

  if (balanceBadge && lpBar && cpBar) {
    const cpPct = Math.min(100, Math.max(0, appState.balance.cp_percent));
    const lpPct = 100 - cpPct;
    lpBar.style.width = `${lpPct}%`;
    cpBar.style.width = `${cpPct}%`;

    if (appState.balance.is_balanced_week) {
      balanceBadge.className = 'px-1.5 py-0.2 rounded text-[10px] font-semibold border border-emerald-500/50 text-emerald-300 bg-emerald-500/10';
      balanceBadge.textContent = `Balanced (${cpPct}% CP)`;
    } else {
      balanceBadge.className = 'px-1.5 py-0.2 rounded text-[10px] font-semibold border border-gold-30 text-gold bg-gold-10';
      balanceBadge.textContent = `Aiming 30% (${cpPct}% CP)`;
    }
  }

  // 4. Today Section (Main Quest)
  const todaySection = document.getElementById('today-section');
  const activeChamps = appState.champions.filter(c => !c.is_benched && !c.is_vitality);

  const mainQuest = appState.today_quests.find(q => q.is_main_quest) || appState.today_quests[0];
  if (mainQuest) {
    document.getElementById('today-champion-name').textContent = mainQuest.champion_name;
    document.getElementById('today-quest-title').textContent = mainQuest.title;
    document.getElementById('today-next-action').textContent = mainQuest.physical_action
      ? `Next action: ${mainQuest.physical_action}`
      : 'Click Start Match to enter deep focus.';
  } else if (activeChamps.length > 0) {
    const firstChamp = activeChamps[0];
    document.getElementById('today-champion-name').textContent = firstChamp.name;
    document.getElementById('today-quest-title').textContent = `Focus session on ${firstChamp.name}`;
    document.getElementById('today-next-action').textContent = `Goal: ${firstChamp.wins_this_week}/${firstChamp.weekly_goal} matches this week`;
  } else {
    document.getElementById('today-champion-name').textContent = 'Get Started';
    document.getElementById('today-quest-title').textContent = 'Create your first Champion to begin';
    document.getElementById('today-next-action').textContent = 'Turn your skills or projects into a game.';
  }

  // 5. Champions Roster Grid
  renderChampionsGrid();

  // 6. Quests List
  renderQuestsList();

  // 7. Recent Match History
  renderHistoryList();
}

function renderChampionsGrid() {
  const grid = document.getElementById('champions-grid');
  if (!grid) return;

  grid.innerHTML = '';
  const champions = appState.champions || [];

  const countEl = document.getElementById('roster-active-count');
  if (countEl) {
    countEl.textContent = `${appState.active_champions_count}/${appState.max_active_champions} Active`;
  }

  champions.forEach(champ => {
    const card = document.createElement('div');
    card.className = `card-deco p-5 flex flex-col justify-between gap-4 ${champ.is_benched ? 'opacity-60 bg-black/40' : ''}`;

    // Crest SVG
    const crestSvg = CREST_SVGS[champ.rank.crest_tier] || CREST_SVGS.Iron;

    // Marks Pips (Iron to Diamond)
    let pipsHtml = '';
    if (champ.rank.marks_total > 0) {
      for (let i = 0; i < champ.rank.marks_total; i++) {
        const isFilled = i < champ.rank.marks;
        pipsHtml += `<div class="pip-diamond ${isFilled ? 'filled' : ''}"></div>`;
      }
    }

    // Role badge & Bench badge
    const roleBadge = `<span class="badge-gold text-[10px] uppercase font-bold tracking-wider">${champ.role}</span>`;
    const benchBadge = champ.is_benched ? `<span class="px-1.5 py-0.5 rounded text-[10px] border border-white/20 text-gray-400">BENCHED</span>` : '';
    const vitalityBadge = champ.is_vitality ? `<span class="px-1.5 py-0.5 rounded text-[10px] border border-emerald-500/40 text-emerald-300">VITALITY</span>` : '';

    // Weekly Goal Progress Bar
    const goalPct = Math.min(100, Math.round((champ.wins_this_week / Math.max(1, champ.weekly_goal)) * 100));

    // Daily Cap (max 3 LP wins)
    const dailyCapHtml = champ.today_wins >= 3
      ? `<span class="text-[10px] text-orange-400" title="Daily LP cap reached (3 wins). Extra matches still count for streaks.">3/3 Daily Cap</span>`
      : `<span class="text-[10px] text-muted">${champ.today_wins}/3 LP Wins Today</span>`;

    card.innerHTML = `
      <div class="flex items-start justify-between">
        <div class="flex items-center gap-2">
          <span class="text-xl">${champ.icon || '⚔️'}</span>
          <div>
            <div class="flex items-center gap-2">
              <h3 class="font-serif font-bold text-base text-white hover:text-gold transition cursor-pointer">${champ.name}</h3>
              ${roleBadge}
              ${benchBadge}
              ${vitalityBadge}
            </div>
            <p class="text-xs text-muted-gold">${champ.total_hours}h total &bull; Mastery ${champ.mastery_level}</p>
          </div>
        </div>

        <!-- Weekly Streak Flame -->
        <div class="flex items-center gap-1 text-xs" title="Weekly Goal Streak">
          <span class="flame-icon text-orange-400 text-sm">🔥</span>
          <span class="font-bold text-white">${champ.weekly_streak.current}w</span>
        </div>
      </div>

      <!-- Rank Crest & Marks Display -->
      <div class="flex items-center gap-4 py-2 border-y border-white/5">
        <div class="w-14 h-14 flex items-center justify-center shrink-0">
          ${crestSvg}
        </div>
        <div class="flex flex-col gap-1">
          <div class="flex items-center gap-2">
            <span class="font-serif font-bold text-sm text-gold">${champ.rank.display_name}</span>
            ${champ.rank.is_master_ready ? '<span class="text-[10px] text-cyan-300 bg-cyan-900/30 px-1 py-0.5 rounded border border-cyan-500/40">Master Ready</span>' : ''}
          </div>
          <span class="text-xs text-muted">${champ.rank.sub_label}</span>
          ${pipsHtml ? `<div class="flex items-center gap-1.5 mt-1">${pipsHtml}</div>` : ''}
        </div>
      </div>

      <!-- Weekly Progress & Daily Cap -->
      <div class="flex flex-col gap-1.5">
        <div class="flex items-center justify-between text-xs">
          <span class="text-muted">Weekly Goal</span>
          <span class="font-mono text-white font-semibold">${champ.wins_this_week}/${champ.weekly_goal} wins</span>
        </div>
        <div class="w-full h-1.5 bg-black/60 rounded-full overflow-hidden border border-white/10">
          <div class="h-full bg-gold transition-all duration-500" style="width: ${goalPct}%;"></div>
        </div>
        <div class="flex items-center justify-between mt-0.5">
          ${dailyCapHtml}
          <span class="text-[10px] text-muted">${champ.default_duration} min matches</span>
        </div>
      </div>

      <!-- Actions -->
      <div class="flex items-center gap-2 pt-1">
        ${!champ.is_vitality ? `
          <button onclick="startMatchForChamp('${champ.id}')" class="btn-deco-gold flex-1 py-2 text-xs flex items-center justify-center gap-1.5">
            <span>Play Match</span>
          </button>
        ` : `
          <button onclick="logQuickCare('workout_or_run')" class="btn-deco-gold flex-1 py-2 text-xs flex items-center justify-center gap-1.5">
            <span>Log Care (+20 CP)</span>
          </button>
        `}
        <button onclick="toggleBenchChampion('${champ.id}', ${!champ.is_benched})" class="px-2.5 py-2 text-xs border border-white/10 hover:border-gold/40 rounded text-muted hover:text-white transition" title="${champ.is_benched ? 'Activate Champion' : 'Move to Bench'}">
          ${champ.is_benched ? 'Unbench' : 'Bench'}
        </button>
      </div>
    `;

    grid.appendChild(card);
  });
}

function renderQuestsList() {
  const list = document.getElementById('quests-list');
  if (!list) return;

  list.innerHTML = '';
  const quests = appState.today_quests || [];

  if (quests.length === 0) {
    list.innerHTML = `<p class="text-xs text-muted italic p-2">No active quests for today. Click '+ Add Task' to add one.</p>`;
    return;
  }

  quests.forEach(q => {
    const item = document.createElement('div');
    item.className = 'flex items-center justify-between p-2.5 rounded bg-black/30 border border-white/5 hover:border-gold/30 transition';
    item.innerHTML = `
      <div class="flex items-center gap-3">
        <input type="checkbox" onchange="completeQuest('${q.id}')" class="rounded border-gold/40 w-4 h-4 cursor-pointer accent-gold">
        <div>
          <p class="text-xs font-semibold text-white ${q.is_main_quest ? 'text-gold' : ''}">${q.title}</p>
          <p class="text-[10px] text-muted-gold">${q.champion_name} &bull; ${q.size}</p>
        </div>
      </div>
      <button onclick="startMatchForChamp('${q.champion_id}')" class="text-xs text-gold hover:underline">Play</button>
    `;
    list.appendChild(item);
  });
}

function renderHistoryList() {
  const list = document.getElementById('history-list');
  if (!list) return;

  list.innerHTML = '';
  const matches = appState.recent_matches || [];

  if (matches.length === 0) {
    list.innerHTML = `<p class="text-xs text-muted italic p-3">No matches completed yet. Click Start Match to log your first session.</p>`;
    return;
  }

  matches.forEach(m => {
    const row = document.createElement('div');
    row.className = 'flex items-center justify-between py-2 text-xs';

    let outcomeBadge = '';
    if (m.outcome === 'shipped') {
      outcomeBadge = `<span class="px-1.5 py-0.5 rounded text-[10px] bg-emerald-500/20 text-emerald-300 border border-emerald-500/40">Shipped</span>`;
    } else if (m.outcome === 'progress') {
      outcomeBadge = `<span class="px-1.5 py-0.5 rounded text-[10px] bg-gold/20 text-gold border border-gold/40">Progress</span>`;
    } else if (m.outcome === 'stuck') {
      outcomeBadge = `<span class="px-1.5 py-0.5 rounded text-[10px] bg-orange-500/20 text-orange-300 border border-orange-500/40">Stuck</span>`;
    } else {
      outcomeBadge = `<span class="px-1.5 py-0.5 rounded text-[10px] bg-gray-500/20 text-gray-400">Abandoned</span>`;
    }

    const dateStr = new Date(m.start_time).toLocaleDateString([], { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' });

    row.innerHTML = `
      <div class="flex items-center gap-3">
        <span class="font-bold" style="color: ${m.champion_color}">${m.champion_name}</span>
        <span class="text-muted text-[11px]">${dateStr}</span>
        <span class="text-gray-400">${m.duration_minutes}m</span>
      </div>
      <div class="flex items-center gap-3">
        ${outcomeBadge}
        <span class="font-mono font-bold text-gold">+${m.lp_earned} LP</span>
      </div>
    `;
    list.appendChild(row);
  });
}

// MATCH TIMER SYSTEM
function startMatchToday() {
  const activeChamps = appState.champions.filter(c => !c.is_benched && !c.is_vitality);
  if (activeChamps.length === 0) {
    openCreateChampionModal();
    return;
  }
  startMatchForChamp(activeChamps[0].id);
}

function startMatchForChamp(championId) {
  const champ = appState.champions.find(c => c.id === championId);
  if (!champ) return;

  activeMatch = {
    championId: champ.id,
    championName: champ.name,
    role: champ.role,
    durationMinutes: champ.default_duration || 25,
    startTime: new Date(),
    endTime: new Date(Date.now() + (champ.default_duration || 25) * 60 * 1000)
  };

  document.getElementById('timer-champ-name').textContent = champ.name;
  document.getElementById('timer-role').textContent = champ.role;

  // Find linked task next action if available
  const task = appState.today_quests.find(q => q.champion_id === champ.id);
  document.getElementById('timer-task-prompt').textContent = task ? task.title : 'Deep Focus Session';
  document.getElementById('timer-physical-action').textContent = task && task.physical_action ? task.physical_action : 'Clear tabs, silence phone, start first step.';

  document.getElementById('match-modal').classList.remove('hidden');
  updateMatchTimerDisplay();

  clearInterval(matchTimerInterval);
  matchTimerInterval = setInterval(updateMatchTimerDisplay, 1000);
}

function updateMatchTimerDisplay() {
  if (!activeMatch) return;

  const now = new Date();
  const totalMs = activeMatch.durationMinutes * 60 * 1000;
  const elapsedMs = now - activeMatch.startTime;
  const remainingMs = Math.max(0, activeMatch.endTime - now);

  const remSec = Math.floor(remainingMs / 1000);
  const minutes = Math.floor(remSec / 60);
  const seconds = remSec % 60;

  const timerText = `${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')}`;
  document.getElementById('timer-countdown').textContent = timerText;

  // Circular ring progress (dasharray is 283)
  const ring = document.getElementById('timer-ring-progress');
  if (ring) {
    const fraction = Math.max(0, Math.min(1, elapsedMs / totalMs));
    const offset = 283 * (1 - fraction);
    ring.style.strokeDashoffset = offset;
  }

  // Auto finish when timer completes
  if (remainingMs <= 0) {
    clearInterval(matchTimerInterval);
    openOutcomeModal();
  }
}

function finishMatchEarly() {
  clearInterval(matchTimerInterval);
  openOutcomeModal();
}

function abandonMatch() {
  if (!confirm('Abandon match? Matches ended under 10 minutes award no LP and no penalty.')) return;
  clearInterval(matchTimerInterval);
  document.getElementById('match-modal').classList.add('hidden');
  activeMatch = null;
}

// OUTCOME MODAL
function openOutcomeModal() {
  document.getElementById('match-modal').classList.add('hidden');
  document.getElementById('outcome-modal').classList.remove('hidden');
  chooseOutcome('progress');
}

function chooseOutcome(outcome) {
  currentOutcomeChoice = outcome;
  const stuckInput = document.getElementById('stuck-input-group');
  if (outcome === 'stuck') {
    stuckInput.classList.remove('hidden');
  } else {
    stuckInput.classList.add('hidden');
  }
}

async function submitOutcome() {
  if (!activeMatch) return;

  const blockerNote = document.getElementById('stuck-blocker-note').value;
  const elapsedMinutes = Math.max(1, Math.round((new Date() - activeMatch.startTime) / (60 * 1000)));

  const payload = {
    champion_id: activeMatch.championId,
    duration_minutes: activeMatch.durationMinutes,
    outcome: currentOutcomeChoice,
    note: '',
    blocker_note: currentOutcomeChoice === 'stuck' ? blockerNote : '',
    start_time: activeMatch.startTime.toISOString()
  };

  try {
    const res = await fetch('/api/matches/finish', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    });
    const data = await res.json();
    document.getElementById('outcome-modal').classList.add('hidden');
    appState = data.state;
    renderApp();
    showVictoryModal(data.victory);
  } catch (err) {
    console.error('Failed to submit outcome:', err);
    alert('Failed to save match. Please try again.');
  } finally {
    activeMatch = null;
  }
}

// VICTORY MODAL & ANIMATION
function showVictoryModal(victory) {
  if (!victory) return;

  document.getElementById('victory-lp-text').textContent = `+${victory.lp_earned} LP`;
  document.getElementById('victory-rank-text').textContent = `${victory.new_rank} &bull; ${victory.marks}/${victory.marks_total} Marks`;

  // Dynamic Crest
  const crestTier = victory.new_rank.split(' ')[0];
  const crestContainer = document.getElementById('victory-crest-container');
  crestContainer.innerHTML = CREST_SVGS[crestTier] || CREST_SVGS.Gold;

  // Pips
  const pipsContainer = document.getElementById('victory-pips-container');
  pipsContainer.innerHTML = '';
  if (victory.marks_total > 0) {
    for (let i = 0; i < victory.marks_total; i++) {
      const isFilled = i < victory.marks;
      pipsContainer.innerHTML += `<div class="pip-diamond ${isFilled ? 'filled' : ''}"></div>`;
    }
  }

  // Streak notice
  const notice = document.getElementById('victory-streak-notice');
  if (victory.is_promoted) {
    notice.className = 'p-3 card-deco w-full text-xs text-gold border-gold/50 bg-gold/10 font-bold';
    notice.textContent = `Rank Promotion! You reached ${victory.new_rank}!`;
  } else if (victory.applied_daily_cap) {
    notice.className = 'p-3 card-deco w-full text-xs text-orange-300 border-orange-500/30 bg-orange-500/10';
    notice.textContent = 'Daily LP cap reached (3 wins). Win counted toward your streak!';
  } else {
    notice.className = 'p-3 card-deco w-full text-xs text-emerald-300 border-emerald-500/30 bg-emerald-500/10';
    notice.textContent = 'Match recorded successfully. Weekly goal progress updated!';
  }

  document.getElementById('victory-modal').classList.remove('hidden');
}

function closeVictoryModal() {
  document.getElementById('victory-modal').classList.add('hidden');
}

function startRecallBreak() {
  closeVictoryModal();
  alert('Recall break started (5 minutes). Relax, hydrate, and stretch. Finished recall awards +2 Care Points!');
  // Automatically award +2 CP
  fetch('/api/care', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ action_type: 'recall_break_finished' })
  }).then(res => res.json()).then(data => {
    appState = data.state;
    renderApp();
  });
}

// CREATE CHAMPION
function openCreateChampionModal() {
  document.getElementById('create-champion-modal').classList.remove('hidden');
}

function closeCreateChampionModal() {
  document.getElementById('create-champion-modal').classList.add('hidden');
}

async function submitCreateChampion(e) {
  e.preventDefault();
  const name = document.getElementById('champ-name-input').value;
  const role = document.getElementById('champ-role-input').value;
  const banked = document.getElementById('champ-banked-input').value;
  const goal = parseInt(document.getElementById('champ-goal-input').value, 10);
  const duration = parseInt(document.getElementById('champ-duration-input').value, 10);
  const color = document.getElementById('champ-color-input').value;
  const icon = document.getElementById('champ-icon-input').value;

  try {
    const res = await fetch('/api/champions', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name, role, banked_section: banked, weekly_goal: goal, default_duration: duration, color, icon
      })
    });
    const data = await res.json();
    closeCreateChampionModal();
    appState = data.state;
    renderApp();
  } catch (err) {
    console.error('Failed to create champion:', err);
  }
}

async function toggleBenchChampion(champId, isBenched) {
  try {
    const res = await fetch('/api/champions/update', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: champId, is_benched: isBenched })
    });
    const data = await res.json();
    appState = data.state;
    renderApp();
  } catch (err) {
    console.error('Failed to toggle bench:', err);
  }
}

// TASKS / QUESTS
function openAddTaskModal() {
  const select = document.getElementById('task-champ-select');
  select.innerHTML = '';
  appState.champions.filter(c => !c.is_vitality).forEach(c => {
    select.innerHTML += `<option value="${c.id}">${c.name} (${c.role})</option>`;
  });
  document.getElementById('add-task-modal').classList.remove('hidden');
}

function closeAddTaskModal() {
  document.getElementById('add-task-modal').classList.add('hidden');
}

async function submitAddTask(e) {
  e.preventDefault();
  const cid = document.getElementById('task-champ-select').value;
  const title = document.getElementById('task-title-input').value;
  const action = document.getElementById('task-action-input').value;
  const isMain = document.getElementById('task-is-main').checked;

  try {
    const res = await fetch('/api/tasks', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        champion_id: cid,
        title,
        physical_action: action,
        is_main_quest: isMain
      })
    });
    const data = await res.json();
    closeAddTaskModal();
    appState = data.state;
    renderApp();
  } catch (err) {
    console.error('Failed to add task:', err);
  }
}

async function completeQuest(taskId) {
  try {
    const res = await fetch('/api/tasks/complete', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: taskId })
    });
    const data = await res.json();
    appState = data.state;
    renderApp();
  } catch (err) {
    console.error('Failed to complete task:', err);
  }
}

// CARE ACTIONS
async function logQuickCare(actionType) {
  try {
    const res = await fetch('/api/care', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ action_type: actionType })
    });
    const data = await res.json();
    appState = data.state;
    renderApp();
    alert(`Logged care action: +${data.care_action.cp_earned} CP! Balance updated.`);
  } catch (err) {
    console.error('Failed to log care:', err);
  }
}

function openBalanceInfo() {
  alert(`70/30 Balance Rule:
Pursuit points (LP) and Care points (CP) combine into your account level.
Aim for at least 30% CP each week. Reaching 25%+ gives all active Champions meeting their goal a +20 LP Balanced Week bonus!`);
}

// CODEX
async function openCodexModal() {
  try {
    if (!codexData) {
      const res = await fetch('/api/codex');
      codexData = await res.json();
    }
    renderCodexNav();
    selectCodexChapter(0);
    document.getElementById('codex-modal').classList.remove('hidden');
  } catch (err) {
    console.error('Failed to open codex:', err);
  }
}

function closeCodexModal() {
  document.getElementById('codex-modal').classList.add('hidden');
}

function renderCodexNav() {
  const list = document.getElementById('codex-nav-list');
  list.innerHTML = '';
  codexData.chapters.forEach((chap, idx) => {
    const btn = document.createElement('button');
    btn.className = `text-left px-2 py-1.5 rounded transition text-gray-400 hover:text-gold hover:bg-gold/10 ${idx === 0 ? 'text-gold bg-gold/10 font-bold' : ''}`;
    btn.textContent = `${idx + 1}. ${chap.title}`;
    btn.onclick = () => {
      document.querySelectorAll('#codex-nav-list button').forEach(b => b.className = 'text-left px-2 py-1.5 rounded transition text-gray-400 hover:text-gold hover:bg-gold/10');
      btn.className = 'text-left px-2 py-1.5 rounded transition text-gold bg-gold/10 font-bold';
      selectCodexChapter(idx);
    };
    list.appendChild(btn);
  });
}

function selectCodexChapter(idx) {
  const chap = codexData.chapters[idx];
  document.getElementById('codex-chapter-number').textContent = `Chapter ${idx + 1}`;
  document.getElementById('codex-chapter-title').textContent = chap.title;
  document.getElementById('codex-one-line').textContent = chap.one_line;

  const howList = document.getElementById('codex-how-it-works');
  howList.innerHTML = '';
  chap.how_it_works.forEach(item => {
    howList.innerHTML += `<li>${item}</li>`;
  });

  const numTbody = document.getElementById('codex-numbers-table');
  numTbody.innerHTML = '';
  chap.numbers.forEach(n => {
    numTbody.innerHTML += `<tr><td class="p-2 text-gray-300">${n.item}</td><td class="p-2 font-mono font-bold text-gold">${n.value}</td></tr>`;
  });

  document.getElementById('codex-example').textContent = chap.example;
}

// KEYBOARD SHORTCUTS
function setupKeyboardShortcuts() {
  document.addEventListener('keydown', (e) => {
    // Avoid triggering when focused on inputs
    if (['INPUT', 'SELECT', 'TEXTAREA'].includes(e.target.tagName)) return;

    if (e.code === 'Space') {
      e.preventDefault();
      if (!activeMatch) {
        startMatchToday();
      }
    } else if (e.key === '?' || (e.key === '/' && e.shiftKey)) {
      e.preventDefault();
      openCodexModal();
    } else if (e.key === 'Escape') {
      closeCodexModal();
      closeCreateChampionModal();
      closeAddTaskModal();
      closeVictoryModal();
    }
  });
}

function showView(view) {
  // Navigation helper
}

function quickFilterChampions(filter) {
  document.querySelectorAll('.filter-tab').forEach(t => t.classList.remove('active'));
  const tab = document.getElementById(`tab-${filter}`);
  if (tab) tab.classList.add('active');

  const cards = document.querySelectorAll('#champions-grid .card-deco');
  cards.forEach(card => {
    if (filter === 'all') {
      card.style.display = 'flex';
    } else if (filter === 'ranked') {
      card.style.display = card.innerText.includes('BENCHED') ? 'none' : 'flex';
    } else if (filter === 'benched') {
      card.style.display = card.innerText.includes('BENCHED') ? 'flex' : 'none';
    }
  });
}
