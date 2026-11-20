/**
 * Habit Arena - Client Application (Option C: The Arcane Hextech)
 * Manages skill trees, match timers, outcomes, quick capture, and energy checks.
 */

let appState = null;
let codexData = null;
let activeMatch = null;
let matchTimerInterval = null;
let victoryAutoDismissTimer = null;
let victoryCountdownInterval = null;
let currentOutcomeChoice = 'progress';
let currentTreeChampionId = null;
let pendingMatchChampionId = null;
let soundEnabled = localStorage.getItem('sound_enabled') === 'true';

// Web Audio API Synthesizer (Section 7: quiet sound effects, off by default)
function toggleSoundFx() {
  soundEnabled = !soundEnabled;
  localStorage.setItem('sound_enabled', soundEnabled);
  updateSoundButtonUi();
  if (soundEnabled) {
    playSynthesizedAudio('mark');
  }
}

function updateSoundButtonUi() {
  const icon = document.getElementById('sound-icon');
  const label = document.getElementById('sound-label');
  if (icon && label) {
    icon.textContent = soundEnabled ? '🔊' : '🔇';
    label.textContent = soundEnabled ? 'Audio On' : 'Audio Off';
  }
}

function playSynthesizedAudio(type) {
  if (!soundEnabled) return;
  try {
    const AudioContext = window.AudioContext || window.webkitAudioContext;
    if (!AudioContext) return;
    const ctx = new AudioContext();

    if (type === 'win') {
      const osc1 = ctx.createOscillator();
      const osc2 = ctx.createOscillator();
      const gain = ctx.createGain();

      osc1.type = 'sine';
      osc2.type = 'triangle';
      osc1.frequency.setValueAtTime(523.25, ctx.currentTime);
      osc1.frequency.exponentialRampToValueAtTime(659.25, ctx.currentTime + 0.3);
      osc2.frequency.setValueAtTime(783.99, ctx.currentTime + 0.1);

      gain.gain.setValueAtTime(0.12, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.85);

      osc1.connect(gain);
      osc2.connect(gain);
      gain.connect(ctx.destination);

      osc1.start();
      osc2.start(ctx.currentTime + 0.1);
      osc1.stop(ctx.currentTime + 0.85);
      osc2.stop(ctx.currentTime + 0.85);
    } else if (type === 'promotion') {
      [261.63, 329.63, 392.00, 523.25].forEach((freq, idx) => {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = 'sine';
        osc.frequency.setValueAtTime(freq, ctx.currentTime + idx * 0.08);
        gain.gain.setValueAtTime(0.15, ctx.currentTime + idx * 0.08);
        gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + idx * 0.08 + 1.2);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(ctx.currentTime + idx * 0.08);
        osc.stop(ctx.currentTime + idx * 0.08 + 1.2);
      });
    } else if (type === 'mark') {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(880, ctx.currentTime);
      gain.gain.setValueAtTime(0.1, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.22);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + 0.22);
    }
  } catch (err) {
    // AudioContext blocked or user interaction required
  }
}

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

document.addEventListener('DOMContentLoaded', () => {
  fetchState();
  setupKeyboardShortcuts();
  setupQuickCaptureBar();
  updateSoundButtonUi();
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

  // 1. Account Level & Season Header
  const lvlBadge = document.getElementById('account-level-badge');
  if (lvlBadge) {
    lvlBadge.textContent = `LVL ${appState.account_level || 1}`;
    lvlBadge.title = `Total Points: ${appState.account_points || 0} (LP + CP)`;
  }

  const seasonEl = document.getElementById('header-season');
  if (seasonEl) {
    seasonEl.textContent = `Season ${appState.season.number}: ${appState.season.theme}`;
  }

  // 2. Prime Hours Pill
  const primePill = document.getElementById('prime-hours-pill');
  if (primePill) {
    if (appState.is_prime_hours) {
      primePill.classList.remove('hidden');
    } else {
      primePill.classList.add('hidden');
    }
  }

  // 3. Global Streaks & Shields
  const dailyStreakEl = document.getElementById('header-daily-streak');
  if (dailyStreakEl) {
    dailyStreakEl.textContent = `${appState.daily_streak.current}`;
  }

  const shieldsEl = document.getElementById('header-shields');
  if (shieldsEl) {
    shieldsEl.textContent = `${appState.daily_streak.shields_available}/3`;
  }

  // 4. Balance Meter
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
      balanceBadge.className = 'px-1.5 py-0.2 rounded text-[10px] font-semibold border border-gold/30 text-gold bg-gold/10';
      balanceBadge.textContent = `30% Target (${cpPct}% CP)`;
    }
  }

  // Overload Guard Card (Section 4i)
  const overloadCard = document.getElementById('overload-card');
  if (overloadCard) {
    if (appState.balance && appState.balance.overload_warning) {
      overloadCard.classList.remove('hidden');
    } else {
      overloadCard.classList.add('hidden');
    }
  }

  // Checkup Ready Banner & Badge (Section 4p)
  const navCheckupBadge = document.getElementById('nav-checkup-badge');
  const checkupReadyBanner = document.getElementById('checkup-ready-banner');
  if (appState.is_checkup_ready) {
    if (navCheckupBadge) navCheckupBadge.classList.remove('hidden');
    if (checkupReadyBanner) checkupReadyBanner.classList.remove('hidden');
  } else {
    if (navCheckupBadge) navCheckupBadge.classList.add('hidden');
    if (checkupReadyBanner) checkupReadyBanner.classList.add('hidden');
  }

  // Pinned Checkup Commitment Card
  const pinnedCard = document.getElementById('pinned-checkup-card');
  if (pinnedCard) {
    if (appState.pinned_checkup) {
      pinnedCard.classList.remove('hidden');
      const p = appState.pinned_checkup;
      const changeEl = document.getElementById('pinned-change-text');
      const questEl = document.getElementById('pinned-quest-text');
      const weekLabel = document.getElementById('pinned-week-label');
      if (changeEl) changeEl.textContent = `Change: ${p.change_note || 'None'}`;
      if (questEl) questEl.textContent = `Main Quest: ${p.main_quest_title || 'None'}`;
      if (weekLabel && p.week_start) weekLabel.textContent = `Week of ${p.week_start}`;
    } else {
      pinnedCard.classList.add('hidden');
    }
  }

  // Clash Banner & Recovery Week Banner (Section 4q)
  const clashBanner = document.getElementById('clash-active-banner');
  if (clashBanner) {
    if (appState.clash) {
      clashBanner.classList.remove('hidden');
      const cName = document.getElementById('clash-champ-name');
      const cTitle = document.getElementById('clash-deadline-title');
      if (cName) cName.textContent = appState.clash.champion_name;
      if (cTitle) cTitle.textContent = `${appState.clash.deadline_title} (Due ${appState.clash.end_date})`;
    } else {
      clashBanner.classList.add('hidden');
    }
  }

  const recoveryBanner = document.getElementById('recovery-active-banner');
  if (recoveryBanner) {
    if (appState.is_recovery_week) {
      recoveryBanner.classList.remove('hidden');
    } else {
      recoveryBanner.classList.add('hidden');
    }
  }

  // 5. Today Section & Landing Strip
  const todayPlayBtn = document.getElementById('today-play-btn');
  if (todayPlayBtn && appState.is_prime_hours) {
    todayPlayBtn.classList.add('btn-prime-glow');
  } else if (todayPlayBtn) {
    todayPlayBtn.classList.remove('btn-prime-glow');
  }

  // Low decision button state
  const lowDecBtn = document.getElementById('low-decision-btn');
  if (lowDecBtn) {
    if (appState.low_decision_mode) {
      lowDecBtn.className = 'px-3 py-2 text-xs rounded border border-cyan-400 bg-cyan-950/40 text-cyan-300 font-bold transition';
      lowDecBtn.textContent = '1-Action Active';
    } else {
      lowDecBtn.className = 'px-3 py-2 text-xs rounded border border-white/10 hover:border-gold/40 text-gray-300 transition';
      lowDecBtn.textContent = '1-Action Mode';
    }
  }

  // Landing strip note
  const landingStrip = document.getElementById('today-landing-strip');
  const landingNote = document.getElementById('today-landing-note');
  if (appState.last_shutdown_note) {
    landingStrip.classList.remove('hidden');
    landingNote.textContent = appState.last_shutdown_note;
  } else {
    landingStrip.classList.add('hidden');
  }

  const activeChamps = appState.champions.filter(c => !c.is_benched && !c.is_vitality);
  const mainQuest = appState.today_quests.find(q => q.is_main_quest) || appState.today_quests[0];

  if (mainQuest) {
    document.getElementById('today-champion-name').textContent = mainQuest.champion_name;
    document.getElementById('today-quest-title').textContent = mainQuest.title;
  } else if (activeChamps.length > 0) {
    const firstChamp = activeChamps[0];
    document.getElementById('today-champion-name').textContent = firstChamp.name;
    document.getElementById('today-quest-title').textContent = `Focus session on ${firstChamp.name}`;
  } else {
    document.getElementById('today-champion-name').textContent = 'Welcome to Habit Arena';
    document.getElementById('today-quest-title').textContent = 'Create your first Champion to begin';
  }

  // 6. Champions Roster Grid
  renderChampionsGrid();

  // 7. Quests List
  renderQuestsList();

  // 8. Match History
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
    const roleClass = `role-${(champ.role || 'personal').toLowerCase()}`;
    const dimmedClass = champ.is_inactive_10d ? 'champion-dimmed' : '';
    card.className = `card-hextech p-5 flex flex-col justify-between gap-4 ${roleClass} ${dimmedClass} ${champ.is_benched ? 'opacity-50' : ''}`;

    const crestSvg = CREST_SVGS[champ.rank.crest_tier] || CREST_SVGS.Iron;

    // Marks Pips
    let pipsHtml = '';
    if (champ.rank.marks_total > 0) {
      for (let i = 0; i < champ.rank.marks_total; i++) {
        const isFilled = i < champ.rank.marks;
        pipsHtml += `<div class="pip-diamond ${isFilled ? 'filled' : ''}"></div>`;
      }
    }

    // Role badge & Inactivity badge
    const roleBadge = `<span class="badge-hextech text-[10px] uppercase font-bold tracking-wider">${champ.role}</span>`;
    const benchBadge = champ.is_benched ? `<span class="px-1.5 py-0.5 rounded text-[10px] border border-white/20 text-gray-400">BENCHED</span>` : '';
    const clashBadge = champ.is_clash ? `<span class="badge-hextech text-[10px] uppercase font-bold text-gold border-gold animate-pulse">CLASH</span>` : '';
    const frozenBadge = champ.is_frozen ? `<span class="px-1.5 py-0.5 rounded text-[10px] border border-cyan-500/40 text-cyan-300 bg-cyan-950/40">FROZEN</span>` : '';
    const inactivityBadge = champ.is_inactive_10d ? `<span class="px-1.5 py-0.5 rounded text-[10px] border border-cyan-500/40 text-cyan-300 bg-cyan-950/40" title="No matches for 10 days">Ready when you are</span>` : '';

    const goalPct = Math.min(100, Math.round((champ.wins_this_week / Math.max(1, champ.weekly_goal)) * 100));

    // Daily Cap (max 3 LP wins)
    const dailyCapHtml = champ.today_wins >= 3
      ? `<span class="text-[10px] text-orange-400" title="Daily LP cap reached (3 wins). Extra matches count for streak.">3/3 Daily Cap</span>`
      : `<span class="text-[10px] text-muted">${champ.today_wins}/3 LP Wins Today</span>`;

    // Prime Hours glow for active play buttons
    const playGlow = appState.is_prime_hours ? 'btn-prime-glow' : '';

    // Scale streak flame by weeks (Section 7)
    let flameScaleClass = 'flame-sm';
    const streakW = champ.weekly_streak.current || 0;
    if (streakW >= 12) flameScaleClass = 'flame-blaze';
    else if (streakW >= 8) flameScaleClass = 'flame-lg';
    else if (streakW >= 4) flameScaleClass = 'flame-md';

    card.innerHTML = `
      <div class="corner-bracket-tl"></div>
      <div class="corner-bracket-br"></div>

      <div class="flex items-start justify-between">
        <div class="flex items-center gap-2.5">
          <span class="text-2xl">${champ.icon || '⚔️'}</span>
          <div>
            <div class="flex items-center gap-2">
              <h3 class="font-serif font-bold text-base text-white hover:text-gold transition cursor-pointer" onclick="openSkillTreeModal('${champ.id}')">${champ.name}</h3>
              ${roleBadge}
              ${benchBadge}
              ${clashBadge}
              ${frozenBadge}
              ${inactivityBadge}
            </div>
            <p class="text-xs text-muted-gold">${champ.total_hours}h lifetime &bull; Mastery ${champ.mastery_level}</p>
          </div>
        </div>

        <div class="flex items-center gap-1 text-xs" title="Weekly Goal Streak">
          <span class="flame-icon ${flameScaleClass} text-orange-400">🔥</span>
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
            ${champ.rank.is_master_ready ? '<span class="text-[10px] text-cyan-300 bg-cyan-900/40 px-1 py-0.5 rounded border border-cyan-500/40">Master Ready</span>' : ''}
          </div>
          <span class="text-xs text-gray-400">${champ.rank.sub_label}</span>
          ${pipsHtml ? `<div class="flex items-center gap-1.5 mt-1">${pipsHtml}</div>` : ''}
        </div>
      </div>

      <!-- Weekly Progress & Daily Cap -->
      <div class="flex flex-col gap-1.5">
        <div class="flex items-center justify-between text-xs">
          <span class="text-gray-400">Weekly Goal</span>
          <span class="font-mono text-white font-semibold">${champ.wins_this_week}/${champ.weekly_goal} wins</span>
        </div>
        <div class="w-full h-1.5 bg-black/60 rounded-full overflow-hidden border border-white/10">
          <div class="h-full bg-gold transition-all duration-500" style="width: ${goalPct}%;"></div>
        </div>
        <div class="flex items-center justify-between mt-0.5">
          ${dailyCapHtml}
          <span class="text-[10px] text-gray-400">${champ.default_duration}m match</span>
        </div>
      </div>

      <!-- Actions -->
      <div class="flex items-center gap-2 pt-1">
        ${!champ.is_vitality ? `
          <button onclick="promptStartMatch('${champ.id}')" class="btn-hextech-gold ${playGlow} flex-1 py-2 text-xs flex items-center justify-center gap-1.5">
            <span>Play Match</span>
          </button>
          <button onclick="openSkillTreeModal('${champ.id}')" class="px-2.5 py-2 text-xs border border-white/10 hover:border-gold/40 rounded text-gray-300 hover:text-white transition" title="View Skill Tree">
            Tree
          </button>
        ` : `
          <button onclick="logQuickCare('workout_or_run')" class="btn-hextech-gold flex-1 py-2 text-xs flex items-center justify-center gap-1.5">
            <span>Log Care (+20 CP)</span>
          </button>
        `}
        <button onclick="toggleBenchChampion('${champ.id}', ${!champ.is_benched})" class="px-2.5 py-2 text-xs border border-white/10 hover:border-gold/40 rounded text-gray-400 hover:text-white transition" title="${champ.is_benched ? 'Activate Champion' : 'Move to Bench'}">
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
    list.innerHTML = `<p class="text-xs text-gray-500 italic p-2">No active quests for today. Type in the top bar to capture one.</p>`;
    return;
  }

  quests.forEach(q => {
    const item = document.createElement('div');
    item.className = 'flex items-center justify-between p-2.5 rounded bg-black/40 border border-white/5 hover:border-gold/30 transition';
    item.innerHTML = `
      <div class="flex items-center gap-3">
        <input type="checkbox" onchange="completeQuest('${q.id}')" class="rounded border-gold/40 w-4 h-4 cursor-pointer accent-gold">
        <div>
          <p class="text-xs font-semibold text-white ${q.is_main_quest ? 'text-gold' : ''}">${q.title}</p>
          <p class="text-[10px] text-muted-gold">${q.champion_name} &bull; ${q.size}</p>
        </div>
      </div>
      <button onclick="promptStartMatch('${q.champion_id}')" class="text-xs text-gold hover:underline">Play</button>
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
    list.innerHTML = `<p class="text-xs text-gray-500 italic p-3">No matches completed yet. Click Start Match to enter your first session.</p>`;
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
        <span class="text-gray-500 text-[11px]">${dateStr}</span>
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

// ENERGY CHECK DIALOG (Section 4b)
function openEnergyCheckDialog() {
  const activeChamps = appState.champions.filter(c => !c.is_benched && !c.is_vitality);
  if (activeChamps.length === 0) {
    openCreateChampionModal();
    return;
  }
  promptStartMatch(activeChamps[0].id);
}

function promptStartMatch(championId) {
  pendingMatchChampionId = championId;
  document.getElementById('energy-modal').classList.remove('hidden');
}

function confirmMatchEnergy(level) {
  document.getElementById('energy-modal').classList.add('hidden');
  const champId = pendingMatchChampionId;
  pendingMatchChampionId = null;

  let duration = 25;
  if (level === 'low') {
    duration = 10; // 10-minute warm-up match (still counts for daily streak)
  }
  startMatchForChamp(champId, duration);
}

// MATCH TIMER
function startMatchForChamp(championId, overrideDuration = null) {
  const champ = appState.champions.find(c => c.id === championId);
  if (!champ) return;

  const duration = overrideDuration || champ.default_duration || 25;

  activeMatch = {
    championId: champ.id,
    championName: champ.name,
    role: champ.role,
    durationMinutes: duration,
    startTime: new Date(),
    endTime: new Date(Date.now() + duration * 60 * 1000)
  };

  document.getElementById('timer-champ-name').textContent = champ.name;
  document.getElementById('timer-role').textContent = champ.role;

  // Physical step from landing strip or task
  const task = appState.today_quests.find(q => q.champion_id === champ.id);
  const physicalAction = appState.last_shutdown_note || (task && task.physical_action ? task.physical_action : 'Clear tabs, silence phone, start first step.');
  document.getElementById('timer-physical-action').textContent = physicalAction;
  document.getElementById('timer-task-prompt').textContent = task ? task.title : 'Deep Focus Session';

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

  document.getElementById('timer-countdown').textContent = `${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')}`;

  const ring = document.getElementById('timer-ring-progress');
  if (ring) {
    const fraction = Math.max(0, Math.min(1, elapsedMs / totalMs));
    ring.style.strokeDashoffset = 283 * (1 - fraction);
  }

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
  if (!confirm('Abandon match? Sessions under 10 minutes earn 0 LP and no penalty.')) return;
  clearInterval(matchTimerInterval);
  document.getElementById('match-modal').classList.add('hidden');
  activeMatch = null;
}

// OUTCOMES & VICTORY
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
  } finally {
    activeMatch = null;
  }
}

function showVictoryModal(victory) {
  if (!victory) return;

  // 1. Digital LP Count-Up Animation (over 900ms)
  const lpEl = document.getElementById('victory-lp-text');
  const targetLp = victory.lp_earned || 0;
  const animDuration = 900;
  const animStart = performance.now();

  function stepCount(now) {
    const elapsed = now - animStart;
    const progress = Math.min(1, elapsed / animDuration);
    // Smooth spring ease-out
    const easeOut = 1 - Math.pow(1 - progress, 3);
    const val = Math.floor(easeOut * targetLp);
    lpEl.textContent = `+${val} LP`;
    if (progress < 1) {
      requestAnimationFrame(stepCount);
    } else {
      lpEl.textContent = `+${targetLp} LP`;
    }
  }
  requestAnimationFrame(stepCount);

  // 2. Rank and Promotion Banner
  document.getElementById('victory-rank-text').textContent = `${victory.new_rank} &bull; ${victory.marks}/${victory.marks_total} Marks`;
  const promoBanner = document.getElementById('victory-promotion-banner');

  if (victory.is_promoted) {
    promoBanner.classList.remove('hidden');
    promoBanner.textContent = `✨ Ascended to ${victory.new_rank}! ✨`;
    playSynthesizedAudio('promotion');
  } else {
    promoBanner.classList.add('hidden');
    playSynthesizedAudio('win');
  }

  // 3. Crest with Ascend or Shimmer Animation
  const crestTier = (victory.new_rank || 'Gold').split(' ')[0];
  const crestContainer = document.getElementById('victory-crest-container');
  crestContainer.innerHTML = CREST_SVGS[crestTier] || CREST_SVGS.Gold;
  if (victory.is_promoted) {
    crestContainer.className = 'relative w-36 h-36 flex items-center justify-center promo-crest-animated';
  } else {
    crestContainer.className = 'relative w-36 h-36 flex items-center justify-center crest-animated';
  }

  // 4. Sequential Diamond Marks Filling Animation
  const pipsContainer = document.getElementById('victory-pips-container');
  pipsContainer.innerHTML = '';
  if (victory.marks_total > 0) {
    for (let i = 0; i < victory.marks_total; i++) {
      const isFilled = i < victory.marks;
      const isNewlyFilled = isFilled && (i >= (victory.marks_before || 0));
      const fillingClass = isNewlyFilled ? 'pip-filling' : '';
      pipsContainer.innerHTML += `<div class="pip-diamond ${isFilled ? 'filled' : ''} ${fillingClass}"></div>`;
    }
  }

  // 5. Banked.md Notice (Section 4g & 4m)
  const bankedNotice = document.getElementById('victory-banked-notice');
  const bankedText = document.getElementById('victory-banked-text');
  if (victory.banked_exported) {
    bankedNotice.classList.remove('hidden');
    bankedText.textContent = `Shipped item exported to Banked.md in Obsidian vault`;
  } else {
    bankedNotice.classList.add('hidden');
  }

  // 6. Streak & Goal Progress
  const notice = document.getElementById('victory-streak-notice');
  if (victory.is_promoted) {
    notice.className = 'p-3 card-hextech w-full text-xs text-gold border-gold/50 bg-gold/10 font-bold';
    notice.textContent = `Rank Promotion! You ascended to ${victory.new_rank}!`;
  } else if (victory.applied_daily_cap) {
    notice.className = 'p-3 card-hextech w-full text-xs text-orange-300 border-orange-500/30 bg-orange-500/10';
    notice.textContent = 'Daily LP cap reached (3 wins). Win protected your streak!';
  } else {
    notice.className = 'p-3 card-hextech w-full text-xs text-emerald-300 border-emerald-500/30 bg-emerald-500/10';
    notice.textContent = 'Session complete. Weekly goal progress updated!';
  }

  // 7. Auto-Dismiss in 3 Seconds (Skippable anytime)
  let countdownSec = 3;
  const countEl = document.getElementById('victory-countdown');
  if (countEl) countEl.textContent = `${countdownSec}`;

  clearInterval(victoryCountdownInterval);
  clearTimeout(victoryAutoDismissTimer);

  victoryCountdownInterval = setInterval(() => {
    countdownSec -= 1;
    if (countEl) countEl.textContent = `${Math.max(0, countdownSec)}`;
    if (countdownSec <= 0) {
      clearInterval(victoryCountdownInterval);
      closeVictoryModal();
    }
  }, 1000);

  document.getElementById('victory-modal').classList.remove('hidden');
}

function handleVictoryModalClick(e) {
  closeVictoryModal();
}

function closeVictoryModal() {
  clearInterval(victoryCountdownInterval);
  clearTimeout(victoryAutoDismissTimer);
  document.getElementById('victory-modal').classList.add('hidden');
}

function startRecallBreak() {
  closeVictoryModal();
  alert('Recall break started (5 minutes). Relax, hydrate, and stretch. Awards +2 Care Points!');
  fetch('/api/care', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ action_type: 'recall_break_finished' })
  }).then(res => res.json()).then(data => {
    appState = data.state;
    renderApp();
  });
}

// SKILL TREE SYSTEM (Section 4d)
function openSkillTreeModal(championId) {
  currentTreeChampionId = championId;
  const champ = appState.champions.find(c => c.id === championId);
  if (!champ) return;

  document.getElementById('tree-champ-name').textContent = `${champ.name} — Skill Tree`;
  document.getElementById('tree-champ-role').textContent = champ.role;

  renderTreeBranches(champ);
  document.getElementById('tree-modal').classList.remove('hidden');
}

function closeTreeModal() {
  document.getElementById('tree-modal').classList.add('hidden');
  currentTreeChampionId = null;
}

function renderTreeBranches(champ) {
  const container = document.getElementById('tree-branches-container');
  container.innerHTML = '';

  const branches = champ.branches || {};
  const branchNames = Object.keys(branches);

  if (branchNames.length === 0) {
    container.innerHTML = `
      <div class="card-hextech p-8 text-center flex flex-col items-center gap-3">
        <span class="text-3xl">🌱</span>
        <h4 class="font-serif font-bold text-base text-gold">Empty Skill Tree</h4>
        <p class="text-xs text-gray-400 max-w-sm">Add the first step of your skill tree to map milestones, unlock branches, and earn +40 LP bonuses.</p>
        <button onclick="openAddNodePrompt()" class="btn-hextech-gold px-4 py-2 text-xs mt-2">+ Add First Node</button>
      </div>
    `;
    return;
  }

  branchNames.forEach(bName => {
    const branchDiv = document.createElement('div');
    branchDiv.className = 'flex flex-col gap-3 card-hextech p-4';

    branchDiv.innerHTML = `
      <div class="flex items-center justify-between border-b border-white/5 pb-2">
        <h4 class="font-serif font-bold text-sm text-gold tracking-wide uppercase">${bName}</h4>
        <span class="text-[10px] text-gray-500">${branches[bName].length} nodes</span>
      </div>
      <div class="grid grid-cols-1 md:grid-cols-3 gap-3 mt-1">
        ${branches[bName].map(node => {
          let stateColor = 'text-gray-400';
          let stateLabel = 'Locked';
          if (node.state === 'ready') { stateColor = 'text-gold'; stateLabel = '⚡ Ready'; }
          if (node.state === 'in_progress') { stateColor = 'text-cyan-300 font-bold'; stateLabel = '⏳ In Progress'; }
          if (node.state === 'done') { stateColor = 'text-emerald-400 font-bold'; stateLabel = '✨ Done (+40 LP)'; }

          return `
            <div class="tree-node-card state-${node.state} p-3 flex flex-col justify-between gap-3">
              <div>
                <span class="text-[10px] ${stateColor} uppercase font-bold tracking-wider">${stateLabel}</span>
                <p class="text-xs font-semibold text-white mt-1">${node.title}</p>
              </div>
              <div class="flex items-center gap-2 pt-2 border-t border-white/5">
                ${node.state === 'ready' ? `
                  <button onclick="setNodeState('${node.id}', 'in_progress')" class="text-[11px] text-cyan-300 hover:underline">Start (WIP 1)</button>
                  <button onclick="setNodeState('${node.id}', 'done')" class="text-[11px] text-emerald-400 hover:underline ml-auto">Mark Done</button>
                ` : ''}
                ${node.state === 'in_progress' ? `
                  <button onclick="setNodeState('${node.id}', 'done')" class="btn-hextech-gold px-2.5 py-1 text-[10px] w-full">Complete (+40 LP)</button>
                ` : ''}
                ${node.state === 'locked' ? `
                  <span class="text-[10px] text-gray-500 italic">Complete previous node to unlock</span>
                ` : ''}
                ${node.state === 'done' ? `
                  <span class="text-[10px] text-emerald-400">Mastered</span>
                ` : ''}
              </div>
            </div>
          `;
        }).join('')}
      </div>
    `;
    container.appendChild(branchDiv);
  });
}

async function setNodeState(nodeId, newState) {
  try {
    const res = await fetch('/api/nodes/update', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: nodeId, state: newState })
    });
    const data = await res.json();
    if (!data.success) {
      alert(data.error || 'Action not allowed');
      return;
    }
    appState = data.state;
    renderApp();
    if (currentTreeChampionId) {
      const champ = appState.champions.find(c => c.id === currentTreeChampionId);
      if (champ) renderTreeBranches(champ);
    }
    if (data.lp_awarded > 0) {
      alert(`Node Complete! +${data.lp_awarded} LP awarded to champion!`);
    }
  } catch (err) {
    console.error('Failed to update node state:', err);
  }
}

async function openAddNodePrompt() {
  if (!currentTreeChampionId) return;
  const title = prompt('Node Title (e.g. Backpropagation Math, Assignment 1):');
  if (!title) return;
  const branch = prompt('Branch Name (e.g. Theory, Assignments, Exam Prep):', 'Theory');
  if (!branch) return;

  try {
    const res = await fetch('/api/nodes/create', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        champion_id: currentTreeChampionId,
        title,
        branch_name: branch
      })
    });
    const data = await res.json();
    appState = data.state;
    renderApp();
    const champ = appState.champions.find(c => c.id === currentTreeChampionId);
    if (champ) renderTreeBranches(champ);
  } catch (err) {
    console.error('Failed to create node:', err);
  }
}

// QUICK CAPTURE SYSTEM (Cmd+K)
function setupQuickCaptureBar() {
  const input = document.getElementById('quick-capture-input');
  if (!input) return;

  input.addEventListener('keydown', async (e) => {
    if (e.key === 'Enter' && input.value.trim()) {
      const text = input.value.trim();
      input.value = '';
      try {
        const res = await fetch('/api/quick-capture', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ text })
        });
        const data = await res.json();
        appState = data.state;
        renderApp();
        alert(`Captured Quest: "${data.task.title}"`);
      } catch (err) {
        console.error('Quick capture failed:', err);
      }
    }
  });
}

function openQuickCaptureModal() {
  const input = document.getElementById('quick-capture-input');
  if (input) {
    input.focus();
    input.scrollIntoView({ behavior: 'smooth' });
  }
}

// DAILY SHUTDOWN (Section 4b & 4g)
function openShutdownModal() {
  document.getElementById('shutdown-modal').classList.remove('hidden');
}

function closeShutdownModal() {
  document.getElementById('shutdown-modal').classList.add('hidden');
}

async function submitShutdownNote() {
  const note = document.getElementById('shutdown-note-input').value.trim();
  if (!note) return;

  try {
    const res = await fetch('/api/shutdown', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ note })
    });
    const data = await res.json();
    closeShutdownModal();
    appState = data.state;
    renderApp();
    alert('Shutdown step recorded! +5 Care Points awarded to Vitality.');
  } catch (err) {
    console.error('Failed to save shutdown note:', err);
  }
}

// LOW DECISION MODE (Section 4g)
async function toggleLowDecisionMode() {
  const current = appState.low_decision_mode;
  try {
    const res = await fetch('/api/settings', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ low_decision_mode: !current })
    });
    const data = await res.json();
    appState = data.state;
    renderApp();
  } catch (err) {
    console.error('Failed to toggle low decision mode:', err);
  }
}

// CHAMPION MODAL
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

// TASKS & CARE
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
    alert(`Logged self-care action: +${data.care_action.cp_earned} CP! Balance updated.`);
  } catch (err) {
    console.error('Failed to log care:', err);
  }
}

function openBalanceInfo() {
  openBalanceModal();
}

function openBalanceModal() {
  if (!appState || !appState.balance) return;
  const b = appState.balance;
  const statusEl = document.getElementById('modal-balance-status');
  const lpBar = document.getElementById('modal-balance-lp-bar');
  const cpBar = document.getElementById('modal-balance-cp-bar');
  const lpLabel = document.getElementById('modal-balance-lp-label');
  const cpLabel = document.getElementById('modal-balance-cp-label');
  const todayCpEl = document.getElementById('modal-today-cp');

  const cpPct = Math.min(100, Math.max(0, b.cp_percent));
  const lpPct = 100 - cpPct;

  if (lpBar && cpBar) {
    lpBar.style.width = `${lpPct}%`;
    cpBar.style.width = `${cpPct}%`;
  }
  if (lpLabel) lpLabel.textContent = `Pursuit: ${b.weekly_lp} LP`;
  if (cpLabel) cpLabel.textContent = `Care: ${b.weekly_cp} CP`;
  if (todayCpEl) todayCpEl.textContent = `${b.today_cp} / ${b.daily_cp_cap} CP`;

  if (statusEl) {
    if (b.is_balanced_week) {
      statusEl.className = 'font-bold text-emerald-400';
      statusEl.textContent = `${cpPct}% CP • Balanced Week Active (+20 LP)`;
    } else {
      statusEl.className = 'font-bold text-gold';
      statusEl.textContent = `${cpPct}% CP • Target: 30% CP`;
    }
  }

  const modal = document.getElementById('balance-modal');
  if (modal) modal.classList.remove('hidden');
}

function closeBalanceModal() {
  const modal = document.getElementById('balance-modal');
  if (modal) modal.classList.add('hidden');
}

async function logQuickCare(actionType) {
  try {
    const res = await fetch('/api/care/log', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ action_type: actionType })
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
      openBalanceModal(); // update modal view
    }
  } catch (err) {
    console.error('Failed to log quick care:', err);
  }
}

async function acceptOverloadRestDay() {
  try {
    const res = await fetch('/api/care/rest-day', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({})
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
    }
  } catch (err) {
    console.error('Failed to accept overload rest day:', err);
  }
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
    if (['INPUT', 'SELECT', 'TEXTAREA'].includes(e.target.tagName)) return;

    if (e.code === 'Space') {
      e.preventDefault();
      if (!activeMatch) {
        openEnergyCheckDialog();
      }
    } else if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
      e.preventDefault();
      openQuickCaptureModal();
    } else if (e.key === '?' || (e.key === '/' && e.shiftKey)) {
      e.preventDefault();
      openCodexModal();
    } else if (e.key.toLowerCase() === 'n') {
      e.preventDefault();
      openAddTaskModal();
    } else if (e.key === 'ArrowRight') {
      const storyModal = document.getElementById('story-modal');
      if (storyModal && !storyModal.classList.contains('hidden')) {
        nextStoryCard();
      }
    } else if (e.key === 'ArrowLeft') {
      const storyModal = document.getElementById('story-modal');
      if (storyModal && !storyModal.classList.contains('hidden')) {
        prevStoryCard();
      }
    } else if (e.key === 'Escape') {
      closeCodexModal();
      closeCreateChampionModal();
      closeAddTaskModal();
      closeVictoryModal();
      closeTreeModal();
      closeShutdownModal();
      closeStatsModal();
      closeCheckupModal();
      closeDeadlinesModal();
      closeSeasonModal();
      closeStoryModal();
      closeSettingsModal();
      closeSyncModal();
      document.getElementById('energy-modal').classList.add('hidden');
    }
  });
}

function showView(view) {}

function quickFilterChampions(filter) {
  document.querySelectorAll('.filter-tab').forEach(t => t.classList.remove('active'));
  const tab = document.getElementById(`tab-${filter}`);
  if (tab) tab.classList.add('active');

  const cards = document.querySelectorAll('#champions-grid .card-hextech');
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

// STATS PAGE (Section 4l)
let currentStatsPeriod = 'season';
let currentStatsChampion = '';

async function openStatsModal() {
  const champSelect = document.getElementById('stats-champion-select');
  if (champSelect && appState && appState.champions) {
    champSelect.innerHTML = '<option value="">All Champions</option>';
    appState.champions.forEach(c => {
      champSelect.innerHTML += `<option value="${c.id}" ${c.id === currentStatsChampion ? 'selected' : ''}>${c.name}</option>`;
    });
  }

  await fetchAndRenderStats();
  document.getElementById('stats-modal').classList.remove('hidden');
}

function closeStatsModal() {
  document.getElementById('stats-modal').classList.add('hidden');
}

function changeStatsPeriod(p) {
  currentStatsPeriod = p;
  document.querySelectorAll('.stats-time-btn').forEach(btn => btn.classList.remove('active'));
  const activeBtn = document.getElementById(`st-${p === 'all_time' ? 'all' : p}`);
  if (activeBtn) activeBtn.classList.add('active');
  fetchAndRenderStats();
}

function changeStatsChampion(cid) {
  currentStatsChampion = cid;
  fetchAndRenderStats();
}

async function fetchAndRenderStats() {
  try {
    const res = await fetch(`/api/stats?period=${currentStatsPeriod}&champion_id=${encodeURIComponent(currentStatsChampion)}`);
    const data = await res.json();
    renderStatsView(data);
  } catch (err) {
    console.error('Failed to fetch stats:', err);
  }
}

function renderStatsView(data) {
  // 1. KPI Tiles
  const hEl = document.getElementById('stat-focus-hours');
  const wEl = document.getElementById('stat-matches-won');
  const srEl = document.getElementById('stat-ship-rate');
  const balEl = document.getElementById('stat-balance-cp');
  const prEl = document.getElementById('stat-prime-rate');
  const psEl = document.getElementById('stat-play-style');

  if (hEl) hEl.textContent = `${data.total_focus_hours}h`;
  if (wEl) wEl.textContent = `${data.wins_count}`;
  if (srEl) srEl.textContent = `${data.ship_rate}%`;
  if (balEl) balEl.textContent = `${data.cp_percent}%`;
  if (prEl) prEl.textContent = `${data.prime_time_hit_rate}%`;
  if (psEl) psEl.textContent = data.play_style || 'The Sprinter';

  // 2. Weekly Focus Bars (12 Weeks)
  const barsContainer = document.getElementById('stats-weekly-bars-container');
  if (barsContainer && data.weekly_bars) {
    barsContainer.innerHTML = '';
    const maxH = Math.max(...data.weekly_bars.map(b => b.hours), 5);
    data.weekly_bars.forEach(b => {
      const pct = Math.max(8, Math.round((b.hours / maxH) * 100));
      barsContainer.innerHTML += `
        <div class="flex-1 flex flex-col items-center gap-1 group">
          <span class="text-[9px] text-muted-gold opacity-0 group-hover:opacity-100 transition">${b.hours}h</span>
          <div class="w-full bg-black/60 rounded-t overflow-hidden flex items-end h-28 border border-white/5">
            <div class="w-full bg-gold hover:bg-gold-light transition-all rounded-t shadow-[0_0_8px_rgba(200,170,110,0.3)]" style="height: ${pct}%;"></div>
          </div>
          <span class="text-[9px] text-gray-400 truncate w-full text-center">${b.label}</span>
        </div>
      `;
    });
  }

  // 3. Calendar Heatmap
  const heatmapEl = document.getElementById('stats-calendar-heatmap');
  if (heatmapEl) {
    heatmapEl.innerHTML = '';
    const today = new Date();
    for (let i = 27; i >= 0; i--) {
      const d = new Date(today);
      d.setDate(today.getDate() - i);
      const dStr = d.toISOString().split('T')[0];
      const mins = (data.calendar_heatmap && data.calendar_heatmap[dStr]) || 0;

      let bgClass = 'bg-black/60 border-white/5';
      if (mins > 60) bgClass = 'bg-gold border-gold';
      else if (mins > 30) bgClass = 'bg-gold/60 border-gold/40';
      else if (mins > 0) bgClass = 'bg-gold/30 border-gold/20';

      heatmapEl.innerHTML += `
        <div class="aspect-square rounded border ${bgClass} flex items-center justify-center text-[9px] text-gray-400" title="${dStr}: ${mins} mins focus">
          ${mins > 0 ? (mins >= 60 ? Math.round(mins/60)+'h' : mins+'m') : ''}
        </div>
      `;
    }
  }

  // 4. Time of Day Distribution
  const todEl = document.getElementById('stats-tod-chart');
  if (todEl && data.time_of_day) {
    todEl.innerHTML = '';
    const maxTod = Math.max(...Object.values(data.time_of_day), 30);
    for (let h = 0; h < 24; h++) {
      const mins = data.time_of_day[h] || 0;
      const pct = Math.max(4, Math.round((mins / maxTod) * 100));
      todEl.innerHTML += `
        <div class="flex-1 flex flex-col items-center gap-1 group" title="${h}:00 - ${mins} mins">
          <div class="w-full bg-black/60 rounded-t h-20 flex items-end">
            <div class="w-full bg-cyan-400 group-hover:bg-cyan-300 transition-all rounded-t" style="height: ${pct}%;"></div>
          </div>
          <span class="text-[8px] text-gray-500">${h % 6 === 0 ? h : ''}</span>
        </div>
      `;
    }
  }

  // 5. Top Blockers
  const blockersEl = document.getElementById('stats-top-blockers');
  if (blockersEl) {
    blockersEl.innerHTML = '';
    if (data.top_blockers && data.top_blockers.length > 0) {
      data.top_blockers.forEach(b => {
        blockersEl.innerHTML += `
          <div class="p-2.5 rounded bg-black/40 border border-orange-500/20 text-xs text-orange-200 flex items-center gap-2">
            <span>🧱</span>
            <span class="truncate">${b}</span>
          </div>
        `;
      });
    } else {
      blockersEl.innerHTML = '<p class="text-xs text-muted italic">No blockers logged in this period.</p>';
    }
  }
}

// WEEKLY CHECKUP (Section 4p)
let currentCheckupStep = 1;
let prevChangeHelpedChoice = 'yes';
let checkupRecapData = null;

async function openCheckupModal() {
  try {
    const res = await fetch('/api/checkup/recap');
    checkupRecapData = await res.json();
    renderCheckupRecap();
    goCheckupStep(1);
    document.getElementById('checkup-modal').classList.remove('hidden');
  } catch (err) {
    console.error('Failed to open checkup modal:', err);
  }
}

function closeCheckupModal() {
  document.getElementById('checkup-modal').classList.add('hidden');
}

function renderCheckupRecap() {
  if (!checkupRecapData) return;
  const d = checkupRecapData;

  const fh = document.getElementById('cu-focus-hours');
  const mw = document.getElementById('cu-matches-won');
  const sr = document.getElementById('cu-ship-rate');
  const gm = document.getElementById('cu-goals-met');
  const tr = document.getElementById('cu-trend-badge');
  const bd = document.getElementById('cu-best-day');
  const tb = document.getElementById('cu-top-blocker');

  if (fh) fh.textContent = `${d.focus_hours}h`;
  if (mw) mw.textContent = `${d.matches_won}`;
  if (sr) sr.textContent = `${d.ship_rate}%`;
  if (gm) gm.textContent = `${d.weekly_goals_met}`;
  if (bd) bd.textContent = `${d.best_day}`;
  if (tb) tb.textContent = `${d.top_blocker}`;

  if (tr) {
    tr.textContent = `Trend: ${d.trend.toUpperCase()} (vs 4-week avg)`;
    if (d.trend === 'up') tr.className = 'badge-hextech text-[10px] text-emerald-400 border-emerald-500/50';
    else if (d.trend === 'down') tr.className = 'badge-hextech text-[10px] text-gray-400 border-gray-600';
    else tr.className = 'badge-hextech text-[10px] text-gold border-gold/40';
  }

  // Pre-fill Step 2 blocked note if top blocker exists
  const blockedInput = document.getElementById('cu-blocked-input');
  if (blockedInput && d.top_blocker && d.top_blocker !== 'No blockers reported') {
    blockedInput.value = d.top_blocker;
  }

  // Render Step 3 Champions Plans
  const plansContainer = document.getElementById('cu-champions-plan-list');
  if (plansContainer && appState && appState.champions) {
    plansContainer.innerHTML = '';
    const active = appState.champions.filter(c => !c.is_retired && !c.is_vitality);
    active.forEach(c => {
      plansContainer.innerHTML += `
        <div class="cu-champ-plan card-hextech p-3 flex items-center justify-between gap-3 text-xs" data-cid="${c.id}">
          <div class="flex items-center gap-2">
            <span class="text-base">${c.icon || '🛡️'}</span>
            <span class="font-semibold text-white">${c.name}</span>
          </div>
          <div class="flex items-center gap-3">
            <div class="flex items-center gap-1.5">
              <span class="text-muted text-[11px]">Goal:</span>
              <input type="number" min="1" max="14" value="${c.weekly_goal || 4}" class="cu-goal-input w-12 bg-black/60 border border-gold/30 text-white p-1 rounded text-center text-xs" onchange="updateCheckupCapacityCheck()">
            </div>
            <select class="cu-mode-select bg-black/60 border border-gold/30 text-white p-1 rounded text-xs" onchange="updateCheckupCapacityCheck()">
              <option value="ranked" ${c.mode === 'ranked' ? 'selected' : ''}>Ranked</option>
              <option value="normal" ${c.mode === 'normal' ? 'selected' : ''}>Normal</option>
              <option value="benched" ${c.is_benched ? 'selected' : ''}>Bench</option>
            </select>
          </div>
        </div>
      `;
    });
    updateCheckupCapacityCheck();
  }
}

function updateCheckupCapacityCheck() {
  const goalInputs = document.querySelectorAll('.cu-goal-input');
  let planned = 0;
  goalInputs.forEach(inp => {
    const card = inp.closest('.cu-champ-plan');
    const mode = card ? card.querySelector('.cu-mode-select').value : 'ranked';
    if (mode !== 'benched') {
      planned += parseInt(inp.value, 10) || 0;
    }
  });

  const capacity = 10;
  const summaryEl = document.getElementById('cu-capacity-summary');
  const alertEl = document.getElementById('cu-capacity-alert');
  if (summaryEl) {
    summaryEl.textContent = `${planned} planned / ${capacity} capacity`;
  }
  if (alertEl) {
    if (planned > capacity) {
      alertEl.className = 'card-hextech p-3 text-xs border-amber-500/50 bg-amber-950/30 text-amber-200 flex items-center justify-between';
      alertEl.innerHTML = `<span>⚠️ Planned ${planned} matches. Capacity is ${capacity}. Lower a goal, bench a Champion, or start Clash?</span>`;
    } else {
      alertEl.className = 'card-hextech p-3 text-xs border-cyan-500/40 bg-cyan-950/20 text-cyan-200 flex items-center justify-between';
      alertEl.innerHTML = `<span>Weekly capacity check: <strong>${planned} planned / ${capacity} capacity</strong></span><span class="text-[10px] text-muted">Sustainable pace</span>`;
    }
  }
}

function goCheckupStep(step) {
  currentCheckupStep = step;
  for (let s = 1; s <= 4; s++) {
    const el = document.getElementById(`cu-step-${s}`);
    const tab = document.getElementById(`cu-step-${s}-tab`);
    if (el) {
      if (s === step) el.classList.remove('hidden');
      else el.classList.add('hidden');
    }
    if (tab) {
      if (s === step) {
        tab.className = 'checkup-step-tab active px-2.5 py-1 rounded text-gold font-bold bg-gold/15 border border-gold/40';
      } else if (s < step) {
        tab.className = 'checkup-step-tab px-2.5 py-1 rounded text-emerald-400 font-semibold';
      } else {
        tab.className = 'checkup-step-tab px-2.5 py-1 rounded text-gray-500';
      }
    }
  }

  if (step === 4) {
    const changeVal = document.getElementById('cu-change-input').value.trim() || 'No single change specified';
    const questVal = document.getElementById('cu-main-quest-input').value.trim() || 'No main quest specified';
    document.getElementById('cu-commit-change').textContent = changeVal;
    document.getElementById('cu-commit-quest').textContent = questVal;

    const summaryList = document.getElementById('cu-commit-goals-summary');
    if (summaryList) {
      summaryList.innerHTML = '<span class="font-semibold text-gold mb-1 block">Champion Goals Next Week:</span>';
      document.querySelectorAll('.cu-champ-plan').forEach(plan => {
        const name = plan.querySelector('span.font-semibold').textContent;
        const goal = plan.querySelector('.cu-goal-input').value;
        const mode = plan.querySelector('.cu-mode-select').value;
        summaryList.innerHTML += `<div class="flex items-center justify-between py-0.5"><span>${name}</span><span class="font-mono">${goal} matches (${mode})</span></div>`;
      });
    }
  }
}

function selectPrevChangeHelp(choice) {
  prevChangeHelpedChoice = choice;
  document.querySelectorAll('.prev-help-btn').forEach(btn => {
    btn.className = 'prev-help-btn px-4 py-1.5 rounded border border-white/10 text-xs text-gray-300 hover:border-gold';
  });
  const activeBtn = document.getElementById(`ph-${choice}`);
  if (activeBtn) {
    activeBtn.className = 'prev-help-btn px-4 py-1.5 rounded border border-emerald-500 bg-emerald-500/20 text-xs text-emerald-300 font-bold';
  }
}

async function commitWeeklyCheckup() {
  try {
    const payload = {
      week_start: checkupRecapData ? checkupRecapData.week_start : new Date().toISOString().split('T')[0],
      worked_note: document.getElementById('cu-worked-input').value.trim(),
      blocked_note: document.getElementById('cu-blocked-input').value.trim(),
      change_note: document.getElementById('cu-change-input').value.trim(),
      prev_change_helped: prevChangeHelpedChoice,
      main_quest_title: document.getElementById('cu-main-quest-input').value.trim(),
      champion_plans: Array.from(document.querySelectorAll('.cu-champ-plan')).map(el => ({
        champion_id: el.dataset.cid,
        weekly_goal: parseInt(el.querySelector('.cu-goal-input').value, 10) || 4,
        mode: el.querySelector('.cu-mode-select').value
      }))
    };

    const res = await fetch('/api/checkup/submit', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
    }
    closeCheckupModal();
    if (typeof playSoundFx === 'function') {
      playSoundFx('victory');
    }
  } catch (err) {
    console.error('Failed to submit weekly checkup:', err);
  }
}

// DEADLINES, BUSY DAYS & CLASH (Section 4q)
function openDeadlinesModal() {
  if (!appState) return;

  // 1. Populate champion dropdown
  const champSelect = document.getElementById('dl-champ-select');
  if (champSelect && appState.champions) {
    champSelect.innerHTML = '';
    const active = appState.champions.filter(c => !c.is_retired && !c.is_vitality);
    active.forEach(c => {
      champSelect.innerHTML += `<option value="${c.id}">${c.name}</option>`;
    });
  }

  // 2. Set min date to today
  const dateInput = document.getElementById('dl-date-input');
  if (dateInput) {
    const todayStr = new Date().toISOString().split('T')[0];
    dateInput.min = todayStr;
    const nextWeek = new Date();
    nextWeek.setDate(nextWeek.getDate() + 7);
    dateInput.value = nextWeek.toISOString().split('T')[0];
  }

  // 3. Render Busy Days Strip (Next 7 days)
  renderBusyDaysStrip();

  // 4. Render Deadlines List & Capacity
  renderDeadlinesList();

  document.getElementById('deadlines-modal').classList.remove('hidden');
}

function closeDeadlinesModal() {
  document.getElementById('deadlines-modal').classList.add('hidden');
}

function renderBusyDaysStrip() {
  const container = document.getElementById('dl-busy-days-strip');
  if (!container || !appState) return;
  container.innerHTML = '';

  const today = new Date();
  const busySet = new Set(appState.busy_days || []);

  for (let i = 0; i < 7; i++) {
    const d = new Date(today);
    d.setDate(today.getDate() + i);
    const dStr = d.toISOString().split('T')[0];
    const dayName = d.toLocaleDateString('en-US', { weekday: 'short' });
    const isBusy = busySet.has(dStr);

    container.innerHTML += `
      <button type="button" onclick="toggleBusyDay('${dStr}')" class="p-2 rounded border flex flex-col items-center gap-1 transition ${isBusy ? 'border-gold bg-gold/20 text-gold shadow-[0_0_8px_rgba(200,170,110,0.3)]' : 'border-white/10 hover:border-gold/40 bg-black/40 text-gray-400'}">
        <span class="text-[10px] font-bold uppercase">${i === 0 ? 'Today' : dayName}</span>
        <span class="text-xs font-mono">${d.getDate()}</span>
        <span class="text-[9px] ${isBusy ? 'text-gold font-bold' : 'text-gray-500'}">${isBusy ? 'Busy' : 'Free'}</span>
      </button>
    `;
  }
}

function renderDeadlinesList() {
  const list = document.getElementById('dl-deadlines-list');
  const capacityText = document.getElementById('dl-capacity-text');
  if (!list || !appState) return;

  const deadlines = appState.deadlines || [];
  const activeDeadlines = deadlines.filter(d => !d.is_done);

  // Capacity check
  let totalHabitGoals = 0;
  (appState.champions || []).forEach(c => {
    if (!c.is_retired && !c.is_vitality && !c.is_benched) {
      totalHabitGoals += (c.effective_weekly_goal || c.weekly_goal || 4);
    }
  });
  let totalDeadlineNeeds = activeDeadlines.reduce((acc, d) => acc + (d.pace.matches_this_week || 0), 0);
  let totalPlanned = totalHabitGoals + totalDeadlineNeeds;
  let capacity = 10;

  if (capacityText) {
    capacityText.textContent = `${totalPlanned} planned / ${capacity} sustainable capacity (${totalHabitGoals} habits + ${totalDeadlineNeeds} deadlines)`;
  }

  list.innerHTML = '';
  if (deadlines.length === 0) {
    list.innerHTML = '<p class="text-xs text-muted italic">No deadlines set. Add a dated project quest above.</p>';
    return;
  }

  deadlines.forEach(dl => {
    const pace = dl.pace;
    let paceBadgeClass = 'border-gold text-gold bg-gold/10';
    if (pace.status === 'Ahead') paceBadgeClass = 'border-emerald-500/50 text-emerald-300 bg-emerald-500/10';
    else if (pace.status === 'Behind') paceBadgeClass = 'border-orange-500/50 text-orange-300 bg-orange-500/10';
    else if (pace.status === 'Done') paceBadgeClass = 'border-gray-500 text-gray-400 bg-black/40';

    const canClash = !appState.clash && pace.days_remaining <= 14 && !dl.is_done;

    list.innerHTML += `
      <div class="card-hextech p-4 flex flex-col gap-3 ${dl.is_done ? 'opacity-50' : 'border-gold/30'}">
        <div class="flex items-start justify-between gap-3">
          <div class="flex items-start gap-3">
            <span class="text-xl">${dl.champion_icon || '🎯'}</span>
            <div>
              <div class="flex items-center gap-2">
                <h4 class="font-serif font-bold text-sm text-white ${dl.is_done ? 'line-through' : ''}">${dl.title}</h4>
                <span class="badge-hextech text-[9px] uppercase">${dl.champion_name}</span>
                <span class="px-1.5 py-0.5 rounded text-[9px] border ${paceBadgeClass} font-bold uppercase">${pace.status}</span>
              </div>
              <p class="text-xs text-muted-gold mt-0.5">Due: ${dl.due_date} (${pace.days_remaining} days left &bull; 1 buffer day kept)</p>
            </div>
          </div>

          <div class="flex items-center gap-2">
            ${!dl.is_done ? `
              <button onclick="startWarmupForDeadline('${encodeURIComponent(dl.next_action)}', '${dl.champion_id}')" class="px-2.5 py-1 rounded border border-cyan-500/40 hover:border-cyan-400 text-cyan-300 text-[11px] transition" title="10-minute warm-up match counts for pace & streak">
                🏃 10m Warm-up
              </button>
            ` : ''}
            ${canClash ? `
              <button onclick="startClashMode('${dl.id}', '${dl.champion_id}')" class="btn-hextech-gold px-3 py-1 text-[11px]" title="Clash: 14-day crunch sprint. +50 LP on victory!">
                ⚔️ Start Clash
              </button>
            ` : ''}
            ${!dl.is_done ? `
              <button onclick="completeDeadline('${dl.id}')" class="px-2.5 py-1 rounded border border-white/20 hover:border-emerald-400 text-gray-300 hover:text-emerald-300 text-[11px] transition">
                ✔ Done
              </button>
            ` : `
              <span class="text-emerald-400 text-xs font-semibold">Completed</span>
            `}
          </div>
        </div>

        <div class="flex flex-col sm:flex-row sm:items-center justify-between text-xs pt-2 border-t border-white/5 gap-2">
          <div class="flex items-center gap-1.5 text-gray-300">
            <span class="text-gold font-bold">Physical Step:</span>
            <span>${dl.next_action || 'Open workspace and review task'}</span>
          </div>
          <span class="text-muted text-[11px] font-mono">${pace.status_message}</span>
        </div>
      </div>
    `;
  });
}

async function submitNewDeadline(e) {
  e.preventDefault();
  const champId = document.getElementById('dl-champ-select').value;
  const title = document.getElementById('dl-title-input').value.trim();
  const dueDate = document.getElementById('dl-date-input').value;
  const sizeVal = document.getElementById('dl-size-select').value;
  const [size, estimate] = sizeVal.split(':');
  const nextAction = document.getElementById('dl-action-input').value.trim();

  try {
    const res = await fetch('/api/deadlines', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        champion_id: champId,
        title: title,
        due_date: dueDate,
        size: size,
        estimate_matches: parseInt(estimate, 10),
        next_action: nextAction
      })
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
      renderDeadlinesList();
      document.getElementById('dl-title-input').value = '';
      document.getElementById('dl-action-input').value = '';
    }
  } catch (err) {
    console.error('Failed to add deadline:', err);
  }
}

async function completeDeadline(dId) {
  try {
    const res = await fetch('/api/deadlines/complete', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: dId })
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
      renderDeadlinesList();
    }
  } catch (err) {
    console.error('Failed to complete deadline:', err);
  }
}

async function toggleBusyDay(dateStr) {
  try {
    const res = await fetch('/api/busy-days/toggle', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ date: dateStr, reason: 'Busy day' })
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
      renderBusyDaysStrip();
      renderDeadlinesList();
    }
  } catch (err) {
    console.error('Failed to toggle busy day:', err);
  }
}

async function startClashMode(deadlineId, champId) {
  const confirmed = confirm('Start Clash crunch mode for this deadline?\n\n• Max 14 days\n• Other champions frozen safely (no streak or rank risk)\n• Daily focus limit rises to 5 hours\n• Finishing on time awards a Clash Victory badge and +50 LP!');
  if (!confirmed) return;

  try {
    const res = await fetch('/api/clash/start', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ deadline_id: deadlineId, champion_id: champId })
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
      closeDeadlinesModal();
    }
  } catch (err) {
    console.error('Failed to start clash:', err);
  }
}

async function finishActiveClash(isVictorious) {
  if (!appState || !appState.clash) return;
  const msg = isVictorious
    ? 'Deliver deadline on time and claim Clash Victory (+50 LP)?\n\nStarts a 7-day Recovery Week with 2x Care Points.'
    : 'End Clash mode? Other champions will unfreeze.';
  if (!confirm(msg)) return;

  try {
    const res = await fetch('/api/clash/finish', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        clash_id: appState.clash.id,
        is_victorious: isVictorious
      })
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
      if (isVictorious && typeof playSoundFx === 'function') {
        playSoundFx('victory');
      }
    }
  } catch (err) {
    console.error('Failed to finish clash:', err);
  }
}

function startWarmupForDeadline(actionEnc, champId) {
  closeDeadlinesModal();
  const nextAction = decodeURIComponent(actionEnc);
  const champ = (appState && appState.champions) ? appState.champions.find(c => c.id === champId) : null;
  selectedChampion = champ;
  selectedTask = { title: nextAction, physical_action: nextAction };
  confirmMatchEnergy('low');
}

// SEASONS, RECAPS & UNLOCKS (Section 4f & 4o)
let currentUnlocksData = null;
let currentStoryCards = [];
let currentStoryIndex = 0;

async function openSeasonModal() {
  if (!appState) return;

  const sBadge = document.getElementById('season-current-badge');
  const sTitle = document.getElementById('season-theme-title');
  const sDates = document.getElementById('season-dates-label');

  if (sBadge && appState.season) {
    sBadge.textContent = `Season ${appState.season.number}: ${appState.season.theme}`;
  }
  if (sTitle && appState.season) {
    sTitle.textContent = `Theme Accent: ${appState.season.accent}`;
  }
  if (sDates && appState.season) {
    sDates.textContent = `${appState.season.start_date} to ${appState.season.end_date} • 17 Weeks Pace`;
  }

  try {
    const res = await fetch('/api/unlocks');
    currentUnlocksData = await res.json();
    renderMilestonesGrid();
  } catch (err) {
    console.error('Failed to fetch unlocks:', err);
  }

  document.getElementById('season-modal').classList.remove('hidden');
}

function closeSeasonModal() {
  document.getElementById('season-modal').classList.add('hidden');
}

function renderMilestonesGrid() {
  const container = document.getElementById('milestones-grid-container');
  const hoursLabel = document.getElementById('milestones-lifetime-hours');
  if (!container || !currentUnlocksData) return;

  if (hoursLabel) {
    hoursLabel.textContent = `${currentUnlocksData.lifetime_hours} Lifetime Focus Hours`;
  }

  container.innerHTML = '';
  currentUnlocksData.milestones.forEach(m => {
    container.innerHTML += `
      <div class="card-hextech p-3 flex flex-col items-center text-center gap-2 ${m.unlocked ? 'border-gold bg-gold/10' : 'opacity-60 border-white/10'}">
        <span class="text-2xl">${m.unlocked ? '💎' : '🔒'}</span>
        <div>
          <span class="font-serif font-bold text-xs ${m.unlocked ? 'text-gold' : 'text-gray-400'}">${m.title}</span>
          <p class="text-[10px] text-muted">${m.hours} Hours Milestone</p>
        </div>
        <div class="w-full bg-black/60 rounded-full h-1.5 overflow-hidden border border-white/5">
          <div class="bg-gold h-full transition-all" style="width: ${m.progress_pct}%;"></div>
        </div>
        <span class="text-[9px] ${m.unlocked ? 'text-emerald-400 font-bold' : 'text-gray-500'}">${m.unlocked ? 'UNLOCKED' : `${m.progress_pct}%`}</span>
      </div>
    `;
  });
}

// FULLSCREEN STORY VIEWER (Section 4l Level 3 & 4)
async function launchStoryRecap(type) {
  try {
    const url = type === 'season'
      ? `/api/season/recap?season=${(appState && appState.season) ? appState.season.number : 1}&year=${new Date().getFullYear()}`
      : `/api/year/wrapped?year=${new Date().getFullYear()}`;
    const res = await fetch(url);
    const data = await res.json();

    currentStoryCards = data.cards || [];
    currentStoryIndex = 0;

    const badge = document.getElementById('story-category-badge');
    if (badge) {
      badge.textContent = type === 'season'
        ? `Season ${data.season_number}: ${data.theme} Recap`
        : `${data.year} Year Wrapped`;
    }

    renderCurrentStoryCard();
    closeSeasonModal();
    document.getElementById('story-modal').classList.remove('hidden');
    if (typeof playSoundFx === 'function') {
      playSoundFx('victory');
    }
  } catch (err) {
    console.error('Failed to launch story recap:', err);
  }
}

function closeStoryModal() {
  document.getElementById('story-modal').classList.add('hidden');
}

function renderCurrentStoryCard() {
  if (!currentStoryCards || currentStoryCards.length === 0) return;
  const card = currentStoryCards[currentStoryIndex];

  // 1. Counter
  const counterEl = document.getElementById('story-counter');
  if (counterEl) {
    counterEl.textContent = `Card ${currentStoryIndex + 1} of ${currentStoryCards.length}`;
  }

  // 2. Progress Bars
  const barsContainer = document.getElementById('story-progress-bars');
  if (barsContainer) {
    barsContainer.innerHTML = '';
    currentStoryCards.forEach((_, idx) => {
      let barClass = 'bg-white/20';
      if (idx === currentStoryIndex) barClass = 'bg-gold shadow-[0_0_8px_rgba(200,170,110,0.8)]';
      else if (idx < currentStoryIndex) barClass = 'bg-emerald-400';
      barsContainer.innerHTML += `<div class="flex-1 h-1 rounded-full ${barClass} transition-all duration-300"></div>`;
    });
  }

  // 3. Card Content
  const titleEl = document.getElementById('story-card-title');
  const statEl = document.getElementById('story-card-stat');
  const subEl = document.getElementById('story-card-subtitle');
  const iconEl = document.getElementById('story-icon');

  if (titleEl) titleEl.textContent = card.title;
  if (statEl) statEl.textContent = card.stat;
  if (subEl) subEl.textContent = card.subtitle;

  const visualIcons = {
    trophy: '🏆',
    champion: '⚔️',
    crest: '🛡️',
    flame: '🔥',
    tree: '🌳',
    vitality: '🌱',
    clock: '⚡',
    summary: '✨',
    books: '📚',
    calendar: '📅',
    journey: '🗺️',
    apex: '👑',
    seasons: '🌓',
    banked: '📝',
    style: '🏅',
    goal: '🎯'
  };

  if (iconEl) {
    iconEl.textContent = visualIcons[card.visual] || '✨';
  }

  // 4. Next Button Label
  const nextBtn = document.getElementById('story-next-btn');
  if (nextBtn) {
    if (currentStoryIndex === currentStoryCards.length - 1) {
      nextBtn.innerHTML = '<span>Finish Story</span><span>✨</span>';
    } else {
      nextBtn.innerHTML = '<span>Next Card</span><span>&rarr;</span>';
    }
  }
}

function nextStoryCard() {
  if (currentStoryIndex < currentStoryCards.length - 1) {
    currentStoryIndex++;
    renderCurrentStoryCard();
  } else {
    closeStoryModal();
  }
}

function prevStoryCard() {
  if (currentStoryIndex > 0) {
    currentStoryIndex--;
    renderCurrentStoryCard();
  }
}

// SETTINGS & BACKUP MANAGER (Section 5 #13 & Section 4k #7)
async function openSettingsModal() {
  if (!appState) return;

  // 1. Shift highlights
  const isMorning = (appState.shift || 'morning') === 'morning';
  const mornBtn = document.getElementById('shift-btn-morning');
  const eveBtn = document.getElementById('shift-btn-evening');
  if (mornBtn && eveBtn) {
    if (isMorning) {
      mornBtn.className = 'p-3 rounded border text-xs flex flex-col gap-1 text-left transition border-gold bg-gold/15 text-gold font-bold';
      eveBtn.className = 'p-3 rounded border text-xs flex flex-col gap-1 text-left transition border-white/10 hover:border-gold/40 text-gray-400';
    } else {
      mornBtn.className = 'p-3 rounded border text-xs flex flex-col gap-1 text-left transition border-white/10 hover:border-gold/40 text-gray-400';
      eveBtn.className = 'p-3 rounded border text-xs flex flex-col gap-1 text-left transition border-gold bg-gold/15 text-gold font-bold';
    }
  }

  // 2. Fetch and render backups
  await fetchAndRenderBackups();

  document.getElementById('settings-modal').classList.remove('hidden');
}

function closeSettingsModal() {
  document.getElementById('settings-modal').classList.add('hidden');
}

async function saveShiftSetting(shiftVal) {
  try {
    const res = await fetch('/api/settings', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ shift: shiftVal })
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
      openSettingsModal();
    }
  } catch (err) {
    console.error('Failed to save shift setting:', err);
  }
}

async function saveObsidianPathSetting() {
  const pInput = document.getElementById('setting-obsidian-path');
  if (!pInput) return;
  const pathVal = pInput.value.trim();

  try {
    const res = await fetch('/api/settings', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ obsidian_vault_path: pathVal })
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
      alert('Obsidian vault directory saved successfully!');
    }
  } catch (err) {
    console.error('Failed to save obsidian path:', err);
  }
}

async function fetchAndRenderBackups() {
  const list = document.getElementById('settings-backups-list');
  if (!list) return;

  try {
    const res = await fetch('/api/backups');
    const data = await res.json();
    const backups = data.backups || [];

    list.innerHTML = '';
    if (backups.length === 0) {
      list.innerHTML = '<p class="text-xs text-muted italic">No backups found.</p>';
      return;
    }

    backups.forEach(b => {
      list.innerHTML += `
        <div class="p-2.5 rounded bg-black/40 border border-white/5 flex items-center justify-between text-xs">
          <div class="flex items-center gap-2">
            <span class="text-gold">💾</span>
            <span class="font-mono text-gray-300 text-[11px]">${b.file_name}</span>
          </div>
          <div class="flex items-center gap-3">
            <span class="text-muted text-[10px]">${b.size_kb} KB</span>
            <span class="text-muted-gold text-[10px]">${b.modified.split('T')[0]}</span>
          </div>
        </div>
      `;
    });
  } catch (err) {
    console.error('Failed to fetch backups:', err);
  }
}

async function triggerManualBackup() {
  try {
    const res = await fetch('/api/backups/create', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({}) });
    const data = await res.json();
    if (data.success) {
      await fetchAndRenderBackups();
      if (typeof playSoundFx === 'function') {
        playSoundFx('victory');
      }
    }
  } catch (err) {
    console.error('Failed to trigger manual backup:', err);
  }
}

// ==========================================
// STAGE 10: IPHONE & ICLOUD SYNC (Section 4n)
// ==========================================

let activePhoneSimTab = 'lockscreen';
let latestSummaryData = null;

async function openSyncModal() {
  const modal = document.getElementById('modal-sync');
  if (!modal) return;
  modal.classList.remove('hidden');

  await fetchSyncStatusAndSummary();
}

function closeSyncModal() {
  const modal = document.getElementById('modal-sync');
  if (modal) modal.classList.add('hidden');
}

async function fetchSyncStatusAndSummary() {
  try {
    const [statusRes, summaryRes] = await Promise.all([
      fetch('/api/sync/status'),
      fetch('/api/sync/summary')
    ]);

    const statusData = await statusRes.json();
    const summaryData = await summaryRes.json();
    latestSummaryData = summaryData;

    // Update status bar
    const lastSyncEl = document.getElementById('sync-last-timestamp');
    const folderInput = document.getElementById('sync-folder-path');
    if (lastSyncEl) {
      if (statusData.last_sync) {
        lastSyncEl.innerText = `Last sync: ${new Date(statusData.last_sync).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}`;
      } else {
        lastSyncEl.innerText = 'Last sync: Initialized';
      }
    }
    if (folderInput) {
      folderInput.value = statusData.configured_folder || statusData.icloud_path || '';
    }

    updatePhoneSimulator(summaryData);
  } catch (err) {
    console.error('Failed to fetch sync status:', err);
  }
}

async function syncWithICloudNow() {
  const syncBtn = event ? event.target.closest('button') : null;
  if (syncBtn) {
    syncBtn.disabled = true;
    syncBtn.innerHTML = '<span>⏳</span><span>Syncing...</span>';
  }

  try {
    const res = await fetch('/api/sync/pull', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({})
    });
    const data = await res.json();

    if (data.state) {
      appState = data.state;
      renderApp();
    }

    await fetchSyncStatusAndSummary();
    if (typeof playSoundFx === 'function') {
      playSoundFx('victory');
    }
  } catch (err) {
    console.error('Failed to sync with iCloud:', err);
  } finally {
    if (syncBtn) {
      syncBtn.disabled = false;
      syncBtn.innerHTML = '<span>🔄</span><span>Sync with iCloud Now</span>';
    }
  }
}

async function simulatePhoneShortcut(shortcutId) {
  // Determine realistic params based on shortcut type
  let params = {};
  const activeChamp = appState && appState.champions && appState.champions.length > 0 ? appState.champions[0].id : 'vitality';

  if (shortcutId === 'start_match') {
    params = { champion_id: activeChamp, duration_minutes: 25 };
  } else if (shortcutId === 'finish_match') {
    params = {
      champion_id: activeChamp,
      outcome: 'shipped',
      duration_minutes: 25,
      note: 'Mobile iPhone focus match',
      blocker_note: ''
    };
  } else if (shortcutId === 'log_care') {
    params = { action_type: 'walk' };
  } else if (shortcutId === 'quick_capture') {
    params = {
      champion_id: activeChamp,
      title: 'Mobile captured task',
      physical_action: 'Open notebook and review plan',
      size: 1
    };
  }

  try {
    const res = await fetch('/api/shortcuts/simulate', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ shortcut_id: shortcutId, params: params })
    });
    const data = await res.json();

    if (data.state) {
      appState = data.state;
      renderApp();
    }

    await fetchSyncStatusAndSummary();
    if (typeof playSoundFx === 'function') {
      playSoundFx('victory');
    }
  } catch (err) {
    console.error('Failed to simulate shortcut:', err);
  }
}

function copyShortcutRecipe(shortcutId) {
  const recipes = {
    start_match: "Hey Siri, Start Match -> Asks Champion -> Appends to iphone.jsonl -> Starts 25m Timer",
    finish_match: "Hey Siri, Finish Match -> Asks Shipped/Progress/Stuck -> Appends to iphone.jsonl",
    log_care: "Hey Siri, Log Care -> Prompts Vitality action -> Appends to iphone.jsonl (+2 to +20 CP)",
    quick_capture: "Hey Siri, Quick Capture -> Prompt task -> Appends to iphone.jsonl"
  };

  const text = recipes[shortcutId] || shortcutId;
  navigator.clipboard.writeText(text).then(() => {
    alert(`Copied shortcut setup recipe to clipboard:\n\n${text}`);
  }).catch(() => {
    prompt('Copy shortcut setup:', text);
  });
}

function switchPhoneSimTab(tabId) {
  activePhoneSimTab = tabId;

  // Toggle button styles
  ['lockscreen', 'widgets', 'ranks', 'json'].forEach(t => {
    const btn = document.getElementById(`sim-tab-${t}`);
    const view = document.getElementById(`sim-view-${t}`);
    if (btn) {
      if (t === tabId) {
        btn.className = 'px-2.5 py-1 rounded bg-gold/20 text-gold font-bold';
      } else {
        btn.className = 'px-2.5 py-1 rounded text-gray-400 hover:text-white';
      }
    }
    if (view) {
      if (t === tabId) {
        view.classList.remove('hidden');
      } else {
        view.classList.add('hidden');
      }
    }
  });

  if (latestSummaryData) {
    updatePhoneSimulator(latestSummaryData);
  }
}

function updatePhoneSimulator(summary) {
  if (!summary) return;

  // 1. Lock Screen view
  const champName = summary.champions && summary.champions.length > 0 ? summary.champions[0].name : 'Habit Arena';
  const activeChampEl = document.getElementById('sim-active-champ');
  if (activeChampEl) activeChampEl.innerText = champName;

  // 2. Widgets view
  const streakEl = document.getElementById('sim-widget-streak');
  const shieldsEl = document.getElementById('sim-widget-shields');
  if (streakEl) streakEl.innerText = summary.daily_streak ? summary.daily_streak.current : 0;
  if (shieldsEl) shieldsEl.innerText = `🛡️ ${summary.daily_streak ? summary.daily_streak.shields_available : 0} shields`;

  const mq = summary.main_quest;
  const mqTitleEl = document.getElementById('sim-widget-mq-title');
  const mqChampEl = document.getElementById('sim-widget-mq-champ');
  const mqActionEl = document.getElementById('sim-widget-mq-action');

  if (mq) {
    if (mqTitleEl) mqTitleEl.innerText = mq.title;
    if (mqChampEl) mqChampEl.innerText = mq.champion_name;
    if (mqActionEl) mqActionEl.innerText = mq.physical_action ? `→ ${mq.physical_action}` : '→ Begin match';
  } else {
    if (mqTitleEl) mqTitleEl.innerText = 'All quests clear! Add one with Quick Capture.';
    if (mqChampEl) mqChampEl.innerText = 'Inbox';
    if (mqActionEl) mqActionEl.innerText = '→ Tap to create';
  }

  // 3. Ranks list
  const ranksContainer = document.getElementById('sim-ranks-list');
  if (ranksContainer && summary.champions) {
    ranksContainer.innerHTML = '';
    summary.champions.forEach(c => {
      ranksContainer.innerHTML += `
        <div class="p-2 rounded bg-white/5 border border-white/5 flex items-center justify-between">
          <div class="flex items-center gap-1.5">
            <span class="w-2 h-2 rounded-full" style="background-color: ${c.color || '#C8AA6E'}"></span>
            <span class="font-medium text-white text-[11px] truncate max-w-[110px]">${c.name}</span>
          </div>
          <div class="flex items-center gap-2">
            <span class="font-serif text-[10px] text-gold font-bold">${c.rank.display_name}</span>
            <span class="text-[9px] text-muted-gold font-mono">${c.rank.marks}/${c.rank.marks_total}</span>
          </div>
        </div>
      `;
    });
  }

  // 4. Raw JSON pre
  const jsonPre = document.getElementById('sim-json-pre');
  if (jsonPre) {
    jsonPre.innerText = JSON.stringify(summary, null, 2);
  }
}

// Trello Settings
async function saveTrelloSettings() {
  const key = document.getElementById('setting-trello-key')?.value.trim() || '';
  const token = document.getElementById('setting-trello-token')?.value.trim() || '';
  const listId = document.getElementById('setting-trello-list')?.value.trim() || '';

  try {
    const res = await fetch('/api/settings', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        trello_key: key,
        trello_token: token,
        trello_list_id: listId
      })
    });
    alert('Trello configuration saved successfully.');
  } catch (err) {
    console.error('Failed to save trello settings:', err);
  }
}

async function importTrelloCardsFromSettings() {
  const key = document.getElementById('setting-trello-key')?.value.trim() || '';
  const token = document.getElementById('setting-trello-token')?.value.trim() || '';
  const listId = document.getElementById('setting-trello-list')?.value.trim() || '';

  try {
    const res = await fetch('/api/trello/import', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ api_key: key, token: token, list_id: listId })
    });
    const data = await res.json();
    if (data.state) {
      appState = data.state;
      renderApp();
    }
    alert(`Imported ${data.imported_count || 0} card(s) from Trello into today's quests.`);
  } catch (err) {
    console.error('Failed to import trello cards:', err);
    alert('Trello import request completed (offline or empty list).');
  }
}
