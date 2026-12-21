/* Beispieldaten: rm_job_creator (Meine Berufe, Gegenzeichnung, Leitung, Verwaltung, Einstellungsangebot, Skill-Check)
   Katalog, Vorlagen, Zonen und Abteilungen kommen aus mocks/rm_job_creator.data.js (erzeugt aus den echten Lua-Dateien). */
(() => {
  const P = window.Preview;
  const DATA = window.PV_JC;
  const now = P.now();
  const D = 86400;
  const CAPS = DATA.capabilities;
  const JOBS = DATA.jobs;
  const capLabel = (k) => (CAPS[k] || {}).label || k;
  const isArr = Array.isArray;
  const objOf = (v) => (v && typeof v === 'object' && !isArr(v) ? v : {});

  // Normalisierung wie der Server: leere Lua-Tabellen kommen als [] an
  for (const def of Object.values(JOBS)) {
    def.pools = isArr(def.pools) ? def.pools : [];
    def.grades.forEach((g) => { g.caps = objOf(g.caps); });
  }
  const versions = {};
  const meta = {
    jobs: [], presets: DATA.presets, matrix: DATA.matrix, activity: DATA.activity, zones: DATA.zones, regions: DATA.regions,
    departments: DATA.departments, capabilities: CAPS, commonParams: DATA.commonParams, factions: DATA.factions,
    immunity: DATA.immunity, searchLevels: DATA.searchLevels, cities: DATA.cities, skillDifficulties: DATA.skillDifficulties,
  };
  const syncList = () => {
    meta.jobs = Object.values(JOBS).map((j) => ({ key: j.key, label: j.label, faction: j.faction, department: j.department, active: j.active !== false, version: j.version, grades: j.grades.length }))
      .sort((a, b) => a.label.localeCompare(b.label));
  };
  syncList();
  versions.sheriff = [
    { version: 3, changed_by: 'char:1001', comment: 'Deputy darf K9 führen', ts: now - 2 * D },
    { version: 2, changed_by: 'char:1001', comment: 'Bußgeld-Limits angehoben', ts: now - 9 * D },
    { version: 1, changed_by: 'system', comment: 'Vorlage', ts: now - 30 * D },
  ];
  JOBS.sheriff.version = 3;
  syncList();

  // Rechte eines Rangs inkl. Vererbung
  const gradeCaps = (job, grade) => {
    const out = {};
    for (const g of job.grades) {
      if (g.grade > grade) break;
      if (job.settings.inheritCaps === false && g.grade !== grade) continue;
      Object.assign(out, g.caps);
    }
    return out;
  };
  const BOSS_CAPS = ['job.hire', 'job.fire', 'job.fire_immediate', 'job.promote', 'job.set_mentor', 'job.view_members', 'job.funds_view',
    'job.funds_deposit', 'job.funds_withdraw', 'job.manage_contracts', 'job.set_escalation', 'job.audit_view'];

  // Eigene Berufe -----------------------------------------------------------
  const membership = { sheriff: { grade: 3, primary: true, duty: 'on' }, stables: { grade: 1, primary: false, duty: 'off' } };
  const jobInfo = (key) => {
    const job = JOBS[key];
    const m = membership[key];
    const g = job.grades.find((x) => x.grade === m.grade);
    const caps = gradeCaps(job, m.grade);
    return {
      name: key, label: job.label, grade: m.grade, gradeLabel: g.label, onDuty: m.duty !== 'off', dutyState: m.duty, faction: job.faction,
      department: job.department, isBoss: g.boss, status: m.status || 'active', probation: !!m.probation, probationUntil: m.probation ? now + 4 * D : null,
      salary: g.salary, description: job.description, isPrimary: m.primary, noticeUntil: m.noticeUntil || null,
      undercoverAvailable: !!(job.settings.undercover && job.settings.undercover.enabled && caps['job.undercover']),
      escalation: key === 'sheriff' ? escalation : 0,
      capabilities: Object.keys(caps).sort().map((k) => ({ key: k, label: capLabel(k) })),
      canManage: BOSS_CAPS.some((c) => caps[c]),
    };
  };
  let escalation = 0;
  let signoffs = [
    { id: 41, summary: 'Kasse: 750,00 $ entnehmen (Munition)', capabilityLabel: capLabel('job.funds_withdraw'), jobLabel: JOBS.sheriff.label,
      requester: 'Sgt. Ruth Calloway', approvals: 0, required: 1, expiresIn: 840 },
    { id: 42, summary: 'Durchsuchung ohne Beschluss: Scheune Hollow', capabilityLabel: capLabel('law.search_warrantless'), jobLabel: JOBS.sheriff.label,
      requester: 'Deputy Amos Fenwick', approvals: 0, required: 1, expiresIn: 300 },
  ];
  const my = () => ({
    name: 'Thomas Granger', isAdmin: true,
    jobs: Object.keys(membership).map(jobInfo),
    delegations: [{ id: 7, capability: 'law.posse', label: capLabel('law.posse'), job: 'sheriff', expiresIn: 1800 }],
    signoffs,
  });

  // Leitung ------------------------------------------------------------------
  const members = [
    { cid: 'char:1001', name: 'Thomas Granger', grade: 3, status: 'active', online: true, onDuty: true },
    { cid: 'char:1002', name: 'Ruth Calloway', grade: 2, status: 'active', online: true, onDuty: true },
    { cid: 'char:1003', name: 'Amos Fenwick', grade: 1, status: 'active', online: true, onDuty: false },
    { cid: 'char:1004', name: 'Eli Whitcombe', grade: 0, status: 'active', probation: true, mentorCid: 'char:1002', online: true, onDuty: true },
    { cid: 'char:1005', name: 'Jonah Pike', grade: 1, status: 'notice', noticeUntil: now + 2 * D, online: false },
  ];
  const dutyWeek = { 'char:1001': 410, 'char:1002': 265, 'char:1003': 95, 'char:1004': 180 };
  let funds = 1245000;
  let contracts = [
    { id: 5, job_key: 'blacksmith', client_job: 'sheriff', title: 'Handschellen für das Büro', item: 'handcuffs', quantity: 12, delivered: 4, reward: 36000, penalty: 8000, status: 'open', due: now + 4 * D },
  ];
  let flags = [
    { id: 91, cid: 'char:1003', flag: 'duty_quota_missed', details: { minutes: 95, quota: 240 }, severity: 1, ts: now - 3 * 3600 },
    { id: 92, cid: 'char:1005', flag: 'fine_burst', details: '6 Bußgelder in 10 Minuten', severity: 2, ts: now - D },
  ];
  let delegations = [{ id: 7, capability: 'law.posse', toCid: 'char:1002', expiresIn: 1800 }];
  const bossData = (key) => {
    const job = JOBS[key] || JOBS.sheriff;
    const caps = gradeCaps(job, membership[key] ? membership[key].grade : 0);
    const perms = {};
    BOSS_CAPS.forEach((c) => { if (caps[c]) perms[c] = true; });
    perms['job.view_members'] = true;
    const delegable = Object.keys(caps).filter((c) => caps[c] && caps[c].delegable).map((c) => ({ key: c, label: capLabel(c) }));
    return {
      job: { key: job.key, label: job.label, maxMembers: job.maxMembers, noticeDays: job.noticeDays, probationDays: job.probationDays,
        escalationLevels: job.settings.escalation ? job.settings.escalation.levels : [], mentor: job.settings.mentor || {},
        grades: job.grades.map((g) => ({ grade: g.grade, label: g.label, salary: g.salary, boss: g.boss })) },
      perms, viaDepartment: false, myGrade: membership[key] ? membership[key].grade : 0, escalation: key === 'sheriff' ? escalation : 0,
      members: key === 'sheriff' ? members : members.slice(0, 2), dutyWeek, quota: job.settings.dutyQuota || {},
      funds: perms['job.funds_view'] ? funds : undefined,
      contracts, jobsList: Object.values(JOBS).filter((j) => j.key !== key).map((j) => ({ key: j.key, label: j.label })),
      flags, delegations, delegable,
    };
  };

  // Live-Pruefung (Auszug der Server-Regeln aus server/conflicts.lua) -----------
  const ZONES = () => new Set(meta.zones.map((z) => z.key).concat(meta.regions.map((r) => r.key)));
  function check(def) {
    const out = [];
    const add = (level, code, message, path) => out.push({ level, code, message, path });
    const grades = def.grades || [];
    if (!grades.length) add('error', 'no_grades', 'Der Job hat keine Raenge.', 'grades');
    if (def.department && !meta.departments.some((x) => x.key === def.department)) add('error', 'unknown_department', `Department "${def.department}" existiert nicht.`, 'department');
    if (!grades.some((g) => g.grade === def.defaultGrade)) add('error', 'default_grade_missing', `Standard-Rang ${def.defaultGrade} existiert nicht.`, 'defaultGrade');
    grades.forEach((g, i) => {
      if (i > 0 && g.salary < grades[i - 1].salary) add('warning', 'salary_inversion', `Rang ${g.grade} (${g.label}) verdient weniger als der Rang darunter.`, 'grades.' + g.grade);
    });
    if (!grades.some((g) => g.boss)) add('warning', 'no_boss', 'Kein Rang ist als Leitung markiert.', 'grades');
    const zones = ZONES();
    let anyHire = false;
    for (const g of grades) {
      for (const [cap, p] of Object.entries(g.caps || {})) {
        const m = CAPS[cap];
        const path = `grades.${g.grade}.caps.${cap}`;
        if (cap === 'job.hire') anyHire = true;
        if (!m) { add('warning', 'unknown_capability', `Unbekannte Capability "${cap}" (Modul nicht geladen?).`, path); continue; }
        if (m.risk === 'critical' && !p.signoff) add('warning', 'critical_without_signoff', `"${m.label}" ist kritisch, aber ohne Zwei-Personen-Freigabe.`, path);
        if (m.economic && !p.max_amount && !p.max_percent && cap !== 'economy.freeze_account') add('warning', 'unlimited_economy', `Wirtschaftseingriff "${m.label}" ohne Limit (max_amount/max_percent).`, path);
        if (def.faction === 'criminal' && ['law', 'government', 'justice'].includes(m.category)) add('error', 'faction_escalation', `Kriminelle Fraktion erhaelt Staatsrecht "${m.label}" (Capability-Eskalation).`, path);
        if (p.delegable && g.grade === 0) add('warning', 'delegable_low_grade', `"${cap}" ist im Einstiegsrang delegierbar.`, path);
        (p.zones || []).forEach((z) => { if (!zones.has(z)) add('error', 'unknown_zone', `Zone "${z}" existiert nicht.`, path); });
      }
    }
    if (!anyHire) add('info', 'no_hire', 'Kein Rang darf einstellen (nur Admins koennen Mitglieder hinzufuegen).', 'grades');
    const s = def.settings || {};
    ['jurisdiction', 'dutyZones'].forEach((f) => (s[f] || []).forEach((z) => { if (!zones.has(z)) add('error', 'unknown_zone', `Zone "${z}" (${f}) existiert nicht.`, 'settings.' + f); }));
    const mix = s.salaryMix || [];
    if (mix.length) {
      const sum = mix.reduce((a, b) => a + (Number(b.share) || 0), 0);
      if (sum !== 100) add('error', 'salary_mix_sum', `Gehaltsanteile ergeben ${sum} % statt 100 %.`, 'settings.salaryMix');
      mix.forEach((x) => {
        if (String(x.source).startsWith('treasury:') && !meta.cities[x.source.slice(9)]) add('error', 'unknown_treasury', `Stadtkasse "${x.source.slice(9)}" existiert nicht.`, 'settings.salaryMix');
      });
    }
    if (s.undercover && s.undercover.enabled && !grades.some((g) => (g.caps || {})['job.undercover'])) add('warning', 'undercover_no_cap', 'Undercover aktiv, aber kein Rang hat "job.undercover".', 'settings.undercover');
    return out;
  }

  // Mini-YAML fuer den Export (nur zur Anzeige)
  const yaml = (v, ind = '') => {
    if (v === null || v === undefined) return 'null';
    if (isArr(v)) return v.length ? v.map((x) => `\n${ind}- ${typeof x === 'object' && x ? yaml(x, ind + '  ').replace(/^\n\s*/, '') : yaml(x)}`).join('') : '[]';
    if (typeof v === 'object') {
      const keys = Object.keys(v);
      return keys.length ? keys.map((k) => `\n${ind}${/^[\w.-]+$/.test(k) ? k : JSON.stringify(k)}: ${typeof v[k] === 'object' && v[k] !== null ? yaml(v[k], ind + '  ') : yaml(v[k])}`).join('') : '{}';
    }
    return typeof v === 'string' ? JSON.stringify(v) : String(v);
  };
  const exportJobs = (keys, format) => {
    const list = (keys === 'all' ? Object.keys(JOBS) : keys).map((k) => JOBS[k]).filter(Boolean);
    return format === 'yaml' ? ('jobs:' + yaml(list, '  ')).trim() + '\n' : JSON.stringify({ jobs: list }, null, 2);
  };

  const fireSignoff = () => {
    const s = { id: 50 + Math.floor(Math.random() * 40), summary: 'Eskalation auf Stufe 2 (Ausnahmezustand)', capabilityLabel: capLabel('job.set_escalation'),
      jobLabel: JOBS.sheriff.label, requester: 'Sgt. Ruth Calloway', approvals: 0, required: 1, expiresIn: 600 };
    signoffs.push(s);
    P.send('signoffNew', s);
  };

  P.define({
    title: 'Job-Creator',
    errors: ['no_permission', 'signoff_required', 'grade_too_high', 'target_outranks', 'amount_exceeds_limit', 'not_in_duty_zone', 'max_jobs_reached', 'offer_declined'],
    scenes: [
      { label: 'Meine Berufe', view: 'jobcreator', data: () => ({ view: 'jobs', data: my() }) },
      { label: 'Gegenzeichnung', view: 'jobcreator', data: () => ({ view: 'signoff', data: my() }) },
      { label: 'Leitung (Sheriff-Büro)', view: 'jobcreator', data: () => ({ view: 'boss', data: bossData('sheriff') }) },
      { label: 'Verwaltung (Admin)', view: 'jobcreator', data: () => ({ view: 'admin', data: meta }) },
      { label: 'Arbeitslos', run(P) {
        const save = Object.assign({}, membership);
        Object.keys(membership).forEach((k) => delete membership[k]);
        P.openView('jobcreator', { view: 'jobs', data: Object.assign(my(), { isAdmin: false, delegations: [], signoffs: [] }) });
        Object.assign(membership, save);
      } },
    ],
    events: [
      { label: 'Einstellungsangebot', run: (P) => P.send('hireOffer', { from: 'Henrietta Moss', job: 'Mietstall Valentine', grade: 'Stallbursche', salary: 1200, probationDays: 5, noticeDays: 2 }, { timeoutSec: 60 }) },
      { label: 'Skill-Check (W A S D E)', run: (P) => P.send('skillCheck', { sequence: ['W', 'A', 'S', 'D', 'E'], windowMs: 1800 }) },
      { label: 'Neue Gegenzeichnung', run: () => fireSignoff() },
    ],
    calls: {
      myJobs() { return P.ok(my()); },
      setDuty(key, state) {
        if (state !== 'off' && key === 'stables' && membership.sheriff.duty !== 'off') return P.fail('not_in_duty_zone');
        membership[key].duty = state; return P.ok(my());
      },
      setPrimary(key) { Object.keys(membership).forEach((k) => { membership[k].primary = k === key; }); return P.ok(my()); },
      resign(key) {
        const job = JOBS[key];
        if (job.noticeDays > 0) { membership[key].status = 'notice'; membership[key].noticeUntil = P.now() + job.noticeDays * D; return P.ok({ mode: 'notice', data: my() }); }
        delete membership[key]; return P.ok({ mode: 'immediate', data: my() });
      },
      signoffList() { return P.ok(signoffs); },
      signoffDecide(id, approve, why) {
        if (!approve && !why) return P.fail('invalid_input');
        signoffs = signoffs.filter((s) => s.id !== id);
        return P.ok(signoffs);
      },
      requestSignoff() { return P.ok({ id: 77 }); },
      bossData(key) { return P.ok(bossData(key)); },
      bossSetGrade(job, cid, grade) {
        const m = members.find((x) => x.cid === cid);
        if (grade >= 3) return P.fail('grade_too_high');
        if (m.grade >= 3) return P.fail('target_outranks');
        m.grade = grade; return P.ok(true);
      },
      bossSetMentor(job, cid, mentor) { members.find((x) => x.cid === cid).mentorCid = mentor || null; return P.ok(true); },
      bossFire(job, cid, immediate) {
        const i = members.findIndex((x) => x.cid === cid);
        if (immediate) members.splice(i, 1); else { members[i].status = 'notice'; members[i].noticeUntil = P.now() + 3 * D; }
        return P.ok(true);
      },
      bossReinstate(job, cid) { const m = members.find((x) => x.cid === cid); m.status = 'active'; delete m.noticeUntil; return P.ok(true); },
      async bossHire(job, id, grade) {
        await P.sleep(2500);
        if (id === 23) return P.fail('offer_declined');
        members.push({ cid: 'char:20' + id, name: id === 21 ? 'Clara Benton' : 'Walt Duggan', grade, status: 'active', probation: true, online: true, onDuty: false });
        return P.ok(true);
      },
      bossFunds(job, mode, amount) {
        if (mode === 'deposit') { funds += amount; return P.ok(true); }
        if (amount > 100000) return P.fail('amount_exceeds_limit');
        if (amount > 50000) return P.fail('signoff_required');
        funds -= amount; return P.ok(true);
      },
      setEscalation(job, level) {
        if (level > 1 && escalation < level) return P.fail('signoff_required');
        escalation = level; return P.ok(true);
      },
      delegate(job, target, cap, minutes) {
        delegations.push({ id: 8 + delegations.length, capability: cap, toCid: 'char:20' + target, expiresIn: minutes * 60 });
        return P.ok(true);
      },
      revokeDelegation(id) { delegations = delegations.filter((d) => d.id !== id); return P.ok(true); },
      contractCreate(job, f) {
        if (!f.title || !f.item || !f.supplierJob) return P.fail('invalid_data');
        if (f.reward > funds) return P.fail('insufficient_funds');
        funds -= f.reward;
        contracts.push({ id: 6 + contracts.length, job_key: f.supplierJob, client_job: job, title: f.title, item: f.item, quantity: f.quantity, delivered: 0,
          reward: f.reward, penalty: f.penalty, status: 'open', due: P.now() + f.days * D });
        return P.ok(true);
      },
      contractCancel(id) { const c = contracts.find((x) => x.id === id); funds += c.reward; contracts = contracts.filter((x) => x.id !== id); return P.ok(true); },
      resolveFlag(id) { flags = flags.filter((f) => f.id !== id); return P.ok(true); },

      adminList() { syncList(); return P.ok(meta); },
      adminGetJob(key) {
        const def = JOBS[key];
        if (!def) return P.fail('unknown_job');
        return P.ok({ def: P.clone(def), versions: versions[key] || [{ version: def.version, changed_by: 'system', comment: 'Vorlage', ts: now - 30 * D }],
          conflicts: check(def), funds: key === 'sheriff' ? funds : 250000, memberCount: key === 'sheriff' ? members.length : 4 });
      },
      adminCheck(draft) { return P.ok(check(draft)); },
      adminSaveJob(draft, comment) {
        const c = check(draft);
        if (c.some((x) => x.level === 'error')) return { ok: false, data: 'conflicts', extra: c };
        const prev = JOBS[draft.key];
        const def = P.clone(draft);
        def.version = prev ? prev.version + 1 : 1;
        JOBS[draft.key] = def;
        (versions[draft.key] = versions[draft.key] || []).unshift({ version: def.version, changed_by: 'char:1001', comment: comment || '', ts: P.now() });
        syncList();
        return P.ok({ version: def.version });
      },
      adminDeleteJob(key, typed) {
        if (typed !== key) return P.fail('confirm_mismatch');
        delete JOBS[key]; syncList(); return P.ok(true);
      },
      adminFromPreset(preset, key, label) {
        const src = JOBS[preset];
        const k = key || preset;
        if (!src) return P.fail('unknown_preset');
        if (key && JOBS[k]) return P.fail('job_exists');
        JOBS[k] = Object.assign(P.clone(src), { key: k, label: label || src.label, version: 1 });
        syncList(); return P.ok(true);
      },
      adminRollback(key, version) {
        const def = JOBS[key];
        def.version += 1;
        versions[key].unshift({ version: def.version, changed_by: 'char:1001', comment: `Rollback auf v${version}`, ts: P.now() });
        syncList(); return P.ok(def.version);
      },
      adminExport(keys, format) { return P.ok(exportJobs(keys, format)); },
      adminImport(text, format, overwrite, dry) {
        let parsed;
        if (format === 'json') { try { parsed = JSON.parse(text); } catch (e) { return P.fail([{ level: 'error', message: 'JSON ungueltig: ' + e.message }]); } }
        const list = parsed ? (isArr(parsed.jobs) ? parsed.jobs : [parsed]) : [{ key: 'import' }];
        return P.ok(list.map((j) => {
          if (JOBS[j.key] && !overwrite) return { level: 'warning', job: j.key, message: 'existiert bereits (übersprungen)' };
          const c = j.grades ? check(Object.assign({ settings: {} }, j)) : [];
          const errors = c.filter((x) => x.level === 'error');
          if (errors.length) return { level: 'error', job: j.key, message: 'Konflikte', conflicts: errors };
          return { level: 'info', job: j.key, message: dry ? 'Probelauf: würde importiert' : 'importiert', warnings: c.filter((x) => x.level === 'warning').length };
        }));
      },
      adminSaveZone(z) {
        if (!/^[a-z0-9_-]+$/.test(z.key || '')) return P.fail('invalid_key');
        meta.zones = meta.zones.filter((x) => x.key !== z.key).concat([z]).sort((a, b) => a.key.localeCompare(b.key));
        return P.ok(true);
      },
      adminZoneHere(key, label, radius) {
        if (!/^[a-z0-9_-]+$/.test(key || '')) return P.fail('invalid_key');
        meta.zones = meta.zones.filter((x) => x.key !== key).concat([{ key, label: label || key, type: 'circle', center: { x: -281.4, y: 803.2, z: 119.4 }, radius }]);
        return P.ok(true);
      },
      adminDeleteZone(key) { meta.zones = meta.zones.filter((x) => x.key !== key); return P.ok(true); },
      adminSaveDepartment(f) {
        if (!/^[a-z0-9_-]+$/.test(f.key || '')) return P.fail('invalid_key');
        if (f.parent === f.key) return P.fail('self_parent');
        meta.departments = meta.departments.filter((x) => x.key !== f.key).concat([P.clone(f)]);
        return P.ok(true);
      },
      adminDeleteDepartment(key) {
        if (Object.values(JOBS).some((j) => j.department === key)) return P.fail('department_in_use');
        meta.departments = meta.departments.filter((x) => x.key !== key); return P.ok(true);
      },
      adminSaveMatrix(a, b, rule) {
        if (a === b) return P.fail('invalid_jobs');
        meta.matrix = meta.matrix.filter((m) => !((m.a === a && m.b === b) || (m.a === b && m.b === a)));
        if (rule !== 'default') meta.matrix.push({ a, b, rule });
        return P.ok(true);
      },
      adminSaveActivity(f) {
        if (!/^[a-z0-9_-]+$/.test(f.key || '')) return P.fail('invalid_key');
        meta.activity = meta.activity.filter((x) => x.key !== f.key).concat([P.clone(f)]);
        return P.ok(true);
      },
      adminDeleteActivity(key) { meta.activity = meta.activity.filter((x) => x.key !== key); return P.ok(true); },
      adminSetMember(target, job, grade) {
        if (job !== 'unemployed' && !JOBS[job].grades.some((g) => g.grade === grade)) return P.fail('unknown_grade');
        return P.ok(true);
      },
      adminFlags() { return P.ok(flags.map((f) => Object.assign({ job_key: 'sheriff' }, f))); },
      adminResolveFlag(id) { flags = flags.filter((f) => f.id !== id); return P.ok(true); },
      adminCheckAll() {
        const rep = {};
        for (const [k, def] of Object.entries(JOBS)) {
          const c = check(def).filter((x) => x.level !== 'info');
          if (c.length) rep[k] = c;
        }
        return P.ok(rep);
      },
    },
    posts: {
      nearbyPlayers: (b) => ({ ok: true, data: b.radius > 5
        ? [{ id: 21, name: 'Clara Benton', dist: 3.2 }, { id: 22, name: 'Walt Duggan', dist: 7.9 }]
        : [{ id: 21, name: 'Clara Benton', dist: 3.2 }, { id: 23, name: 'Silas Hollow', dist: 4.6 }] }),
      myCoords: () => ({ ok: true, data: { x: -281.4, y: 803.2, z: 119.4 } }),
      hireAnswer: () => ({ ok: true }),
      skillResult: () => ({ ok: true }),
    },
  });
})();
