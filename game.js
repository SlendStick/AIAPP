(() => {
  const canvas = document.getElementById('game');
  const ctx = canvas.getContext('2d');
  const W = 1000, H = 560, FLOOR = 475;
  const $ = (id) => document.getElementById(id);
  const ui = {
    intro: $('intro-screen'), result: $('result-screen'), pause: $('pause-overlay'), pauseButton: $('pause-button'),
    start: $('start-button'), rematch: $('rematch-button'), pauseToggle: $('pause-button'), resume: $('resume-button'),
    health1: $('left-health'), health2: $('right-health'), meter1: $('left-meter'), meter2: $('right-meter'),
    timer: $('timer'), leftStatus: $('left-status'), rightStatus: $('right-status'), resultTitle: $('result-title'), resultCopy: $('result-copy'),
    mode: $('mode-switch'), modeLabel: $('mode-label'), player2Label: $('player2-label'), sound: $('sound-toggle'), combo: $('combo-label')
  };
  const keys = new Set();
  let active = false, paused = false, twoPlayer = false, soundOn = true, audioCtx = null;
  let lastTime = 0, elapsed = 0, shake = 0, particles = [], sparks = [], cityLights = [];
  let comboExpiry = 0;

  const makeFighter = (id, x, color, glow, face) => ({
    id, x, y: FLOOR, vx: 0, vy: 0, color, glow, face, health: 100, meter: 0, grounded: true,
    attack: null, attackTime: 0, attackHit: false, hitstun: 0, block: false, dash: 0, invuln: 0, combo: 0, lastHit: 0, aiThink: 0
  });
  let p1, p2;
  const reset = () => {
    p1 = makeFighter(1, 340, '#58dcff', '#31baff', 1);
    p2 = makeFighter(2, 660, '#ff668a', '#ff3c72', -1);
    elapsed = 0; particles = []; sparks = []; shake = 0; comboExpiry = 0;
    ui.health1.style.width = '100%'; ui.health2.style.width = '100%'; ui.meter1.style.width = '0%'; ui.meter2.style.width = '0%';
    ui.timer.innerHTML = '<span class="timer-line"></span>99<span class="timer-suffix">″</span>';
    ui.leftStatus.textContent = 'ГОТОВ К БОЮ'; ui.rightStatus.textContent = twoPlayer ? 'ИГРОК 2' : 'БОЕВОЙ ИИ';
  };
  reset();

  function sound(type, power = 1) {
    if (!soundOn) return;
    try {
      audioCtx ||= new (window.AudioContext || window.webkitAudioContext)();
      if (audioCtx.state === 'suspended') audioCtx.resume();
      const osc = audioCtx.createOscillator(), gain = audioCtx.createGain();
      const now = audioCtx.currentTime;
      osc.type = type === 'hit' ? 'square' : 'sawtooth';
      osc.frequency.setValueAtTime(type === 'hit' ? 150 + power * 40 : 280, now);
      osc.frequency.exponentialRampToValueAtTime(type === 'hit' ? 55 : 80, now + (type === 'hit' ? .12 : .08));
      gain.gain.setValueAtTime(type === 'hit' ? .055 : .018, now);
      gain.gain.exponentialRampToValueAtTime(.001, now + .13);
      osc.connect(gain); gain.connect(audioCtx.destination); osc.start(now); osc.stop(now + .14);
    } catch (_) {}
  }

  function startGame() {
    reset(); active = true; paused = false;
    ui.intro.classList.add('hidden'); ui.result.classList.add('hidden'); ui.pause.classList.add('hidden'); ui.pauseButton.classList.remove('hidden');
    lastTime = performance.now();
    sound('start');
  }
  function endGame(winner, timeout = false) {
    active = false; ui.pauseButton.classList.add('hidden'); ui.result.classList.remove('hidden');
    const win = winner === 1;
    ui.resultTitle.textContent = timeout ? (win ? 'ПОБЕДА ПО ОЧКАМ' : 'ПОРАЖЕНИЕ') : (win ? 'ПОБЕДА' : (twoPlayer ? 'ПОБЕДА ИГРОКА 2' : 'ПОРАЖЕНИЕ'));
    ui.resultTitle.style.color = win ? 'var(--blue)' : 'var(--pink)';
    ui.resultCopy.textContent = win ? 'Арена помнит твоё имя.' : (twoPlayer ? 'Соперник забрал этот раунд.' : 'Поднимайся. Реванш уже ждёт.');
    sound('hit', 1.5);
  }
  function togglePause() {
    if (!active) return;
    paused = !paused; ui.pause.classList.toggle('hidden', !paused);
    if (!paused) lastTime = performance.now();
  }
  ui.start.addEventListener('click', startGame);
  ui.rematch.addEventListener('click', startGame);
  ui.resume.addEventListener('click', togglePause);
  ui.pauseToggle.addEventListener('click', togglePause);
  $('how-button').addEventListener('click', () => $('controls-card').scrollIntoView({behavior:'smooth',block:'center'}));
  ui.mode.addEventListener('click', () => {
    twoPlayer = !twoPlayer;
    ui.mode.innerHTML = `<span class="mode-dot"></span> ${twoPlayer ? 'ЛОКАЛЬНЫЙ VS' : 'ИГРА ПРОТИВ ИИ'} <span class="switch-arrows">⇄</span>`;
    ui.modeLabel.textContent = twoPlayer ? '2 ИГРОКА' : 'ТРЕНИРОВКА';
    ui.player2Label.textContent = twoPlayer ? 'ИГРОК 2' : 'БОЕВОЙ ИИ';
    $('right-status').textContent = twoPlayer ? 'ИГРОК 2' : 'БОЕВОЙ ИИ';
  });
  ui.sound.addEventListener('click', () => { soundOn = !soundOn; ui.sound.classList.toggle('muted', !soundOn); ui.sound.setAttribute('aria-label', soundOn ? 'Звук включён' : 'Звук выключен'); $('sound-toggle').querySelector('.sound-state').textContent = soundOn ? 'ЗВУК ВКЛ' : 'ЗВУК ВЫКЛ'; if (soundOn) sound('start'); });

  const keyMap = {
    KeyA: ['p1','left'], KeyD: ['p1','right'], KeyW: ['p1','jump'], KeyS: ['p1','block'], KeyF: ['p1','light'], KeyG: ['p1','heavy'], KeyH: ['p1','dash'], ShiftLeft: ['p1','special'],
    ArrowLeft: ['p2','left'], ArrowRight: ['p2','right'], ArrowUp: ['p2','jump'], ArrowDown: ['p2','block'], KeyJ: ['p2','light'], KeyK: ['p2','heavy'], KeyL: ['p2','dash'], ShiftRight: ['p2','special']
  };
  window.addEventListener('keydown', e => {
    if (['ArrowLeft','ArrowRight','ArrowUp','ArrowDown','Space'].includes(e.code)) e.preventDefault();
    if (e.repeat) return;
    keys.add(e.code);
    if (e.code === 'Enter' && !active) startGame();
    if (e.code === 'KeyP' || e.code === 'Escape') togglePause();
    if (!active || paused) return;
    const mapped = keyMap[e.code];
    if (mapped) {
      const [who, action] = mapped;
      if (who === 'p1' || twoPlayer) actionInput(who === 'p1' ? p1 : p2, action);
    }
    if (e.code === 'Space') { p1.block = true; }
    if (e.code === 'ShiftLeft') actionInput(p1, 'special');
  });
  window.addEventListener('keyup', e => {
    keys.delete(e.code);
    if (e.code === 'Space' || e.code === 'KeyS') p1.block = false;
    if (e.code === 'ArrowDown') p2.block = false;
  });
  function actionInput(f, action) {
    if (!active || paused || f.hitstun > 0) return;
    if (action === 'jump') { if (f.grounded) { f.vy = -10.7; f.grounded = false; sound('start'); } return; }
    if (action === 'block') { f.block = true; return; }
    if (action === 'dash') { if (f.dash <= 0) { f.dash = 15; f.vx = f.face * 10; f.invuln = 8; burst(f.x, f.y - 47, f.glow, 8); sound('dash'); } return; }
    if (action === 'special') {
      if (f.meter >= 100 && !f.attack) { f.meter = 0; f.attack = 'special'; f.attackTime = 40; f.attackHit = false; f.vx = f.face * 2.2; burst(f.x + f.face * 26, f.y - 50, f.glow, 24); sound('dash', 1.5); }
      return;
    }
    if (!f.attack || f.attackTime < 8) {
      f.attack = action; f.attackTime = action === 'heavy' ? 30 : 22; f.attackHit = false; f.block = false;
      sound('start');
    }
  }

  function burst(x,y,color,count) {
    for(let i=0;i<count;i++) {
      const a=Math.random()*Math.PI*2, speed=1+Math.random()*5;
      particles.push({x,y,vx:Math.cos(a)*speed,vy:Math.sin(a)*speed-1,life:18+Math.random()*25,max:43,color,size:1+Math.random()*3});
    }
  }
  function hit(attacker, defender, kind) {
    if (defender.invuln > 0 || defender.hitstun > 0) return;
    const special = kind === 'special', heavy = kind === 'heavy';
    const reach = special ? 150 : (heavy ? 78 : 62);
    if (Math.abs(attacker.x - defender.x) > reach || Math.abs(attacker.y - defender.y) > 83) return;
    const facingTarget = (defender.x - attacker.x) * attacker.face > -6;
    if (!facingTarget) return;
    const blocked = defender.block && defender.grounded && defender.face === -attacker.face;
    const damage = blocked ? (special ? 6 : heavy ? 3 : 1) : (special ? 24 : heavy ? 14 : 8);
    defender.health = Math.max(0, defender.health - damage);
    attacker.meter = Math.min(100, attacker.meter + (blocked ? 5 : (special ? 0 : 17)));
    defender.meter = Math.min(100, defender.meter + (blocked ? 6 : 10));
    attacker.combo = elapsed - attacker.lastHit < 2.3 ? attacker.combo + 1 : 1; attacker.lastHit = elapsed;
    if (attacker.combo >= 2) { ui.combo.textContent = `${attacker.combo} УДАРА`; ui.combo.classList.add('show'); comboExpiry = elapsed + 1.25; }
    if (!blocked) {
      defender.hitstun = special ? 32 : heavy ? 24 : 16;
      defender.vx = attacker.face * (special ? 9 : heavy ? 6 : 4.2);
      if (special) defender.vy = -4.8;
    } else { defender.vx = attacker.face * 1.5; }
    const px = defender.x - attacker.face * 24, py = defender.y - 53;
    burst(px, py, blocked ? '#f6df87' : attacker.glow, blocked ? 10 : 15);
    sparks.push({x:px,y:py,life:18,color:blocked?'#fff0a1':attacker.glow});
    shake = special ? 13 : heavy ? 7 : 4; sound('hit', damage / 8);
    if (defender.health <= 0) endGame(attacker.id);
  }

  function updateFighter(f, opponent, dt) {
    const step = dt * 60;
    f.invuln = Math.max(0, f.invuln - step); f.dash = Math.max(0, f.dash - step); f.hitstun = Math.max(0, f.hitstun - step);
    if (f.attack) {
      f.attackTime -= step;
      const activeWindow = f.attack === 'special' ? f.attackTime < 28 && f.attackTime > 11 : f.attack === 'heavy' ? f.attackTime < 21 && f.attackTime > 12 : f.attackTime < 15 && f.attackTime > 8;
      if (activeWindow && !f.attackHit) { f.attackHit = true; hit(f, opponent, f.attack); }
      if (f.attackTime <= 0) f.attack = null;
    }
    if (f.hitstun > 0) f.x += f.vx * step;
    else if (f.dash > 0) f.x += f.vx * step;
    else {
      const left = f.id === 1 ? keys.has('KeyA') : keys.has('ArrowLeft');
      const right = f.id === 1 ? keys.has('KeyD') : keys.has('ArrowRight');
      let dir = (right ? 1 : 0) - (left ? 1 : 0);
      if (f.id === 2 && !twoPlayer) dir = aiMove(f, opponent);
      if (!f.attack && !f.block && f.hitstun <= 0) f.vx = dir * (f.id === 1 ? 3.4 : 3.15);
      else f.vx *= .82;
      f.x += f.vx * step;
      if (f.id === 1 && keys.has('KeyW') && f.grounded) { f.vy = -10.7; f.grounded = false; }
      if (f.id === 2 && twoPlayer && keys.has('ArrowUp') && f.grounded) { f.vy = -10.7; f.grounded = false; }
    }
    f.vy += .48 * step; f.y += f.vy * step;
    if (f.y >= FLOOR) { f.y = FLOOR; f.vy = 0; f.grounded = true; }
    f.x = Math.max(74, Math.min(W - 74, f.x));
    if (f.hitstun <= 0 && f.dash <= 0 && f.x > 74 && f.x < W - 74) f.vx *= .84;
    if (f.block && !f.attack) f.vx *= .76;
    if (Math.abs(f.x - opponent.x) > 40) f.face = f.x < opponent.x ? 1 : -1;
  }
  function aiMove(f, opponent) {
    const d = Math.abs(opponent.x - f.x), dir = f.x < opponent.x ? 1 : -1;
    f.aiThink -= 1/60;
    if (f.hitstun > 0) return 0;
    if (!f.aiThink) f.aiThink = .18 + Math.random() * .32;
    if (d > 135) return dir;
    if (d > 85 && Math.random() < .55) return dir * .5;
    if (!f.attack && f.aiThink < .12) {
      if (f.meter >= 100 && d < 160 && Math.random() < .25) actionInput(f, 'special');
      else if (d < 85) actionInput(f, Math.random() < .34 ? 'heavy' : 'light');
      f.aiThink = .5 + Math.random() * .6;
    }
    f.block = !f.attack && d < 85 && opponent.attack && Math.random() < .32;
    if (d < 60 && !f.attack && Math.random() < .008) actionInput(f, 'dash');
    return d < 65 ? -dir * .12 : 0;
  }

  function update(dt) {
    const step = Math.min(dt, .035);
    elapsed += step; shake = Math.max(0, shake - step * 35);
    if (!active || paused) return;
    updateFighter(p1,p2,step); updateFighter(p2,p1,step);
    const left = Math.max(0, Math.ceil(99 - elapsed));
    ui.timer.innerHTML = `<span class="timer-line"></span>${String(left).padStart(2,'0')}<span class="timer-suffix">″</span>`;
    ui.health1.style.width = `${p1.health}%`; ui.health2.style.width = `${p2.health}%`;
    ui.meter1.style.width = `${p1.meter}%`; ui.meter2.style.width = `${p2.meter}%`;
    ui.leftStatus.textContent = p1.meter >= 100 ? 'СПЕЦПРИЁМ ГОТОВ' : p1.health < 30 ? 'КРИТИЧЕСКОЕ СОСТОЯНИЕ' : 'ГОТОВ К БОЮ';
    ui.rightStatus.textContent = p2.meter >= 100 ? 'СПЕЦПРИЁМ ГОТОВ' : twoPlayer ? 'ИГРОК 2' : 'БОЕВОЙ ИИ';
    if (elapsed > comboExpiry) ui.combo.classList.remove('show');
    for (const p of particles) { p.x += p.vx * step * 4; p.y += p.vy * step * 4; p.vy += .14 * step * 60; p.life -= step * 60; }
    particles = particles.filter(p=>p.life>0);
    for (const s of sparks) s.life -= step*60; sparks=sparks.filter(s=>s.life>0);
    if (left <= 0) endGame(p1.health >= p2.health ? 1 : 2, true);
  }

  function drawBackground(t) {
    const sky = ctx.createLinearGradient(0,0,0,H); sky.addColorStop(0,'#111831'); sky.addColorStop(.63,'#171c35'); sky.addColorStop(1,'#0a0e1b'); ctx.fillStyle=sky; ctx.fillRect(0,0,W,H);
    // hazy moon and distant architecture
    const halo=ctx.createRadialGradient(500,250,10,500,250,300); halo.addColorStop(0,'#7786c118'); halo.addColorStop(1,'#7386ce00');ctx.fillStyle=halo;ctx.fillRect(180,80,640,330);
    ctx.fillStyle='#1a2037';
    for(let i=0;i<16;i++) { const x=i*73-5, h=100+((i*47)%128); ctx.fillRect(x,FLOOR-h,55,h); ctx.fillStyle=i%2?'#202741':'#181f36'; ctx.fillRect(x+5,FLOOR-h+7,45,3); ctx.fillStyle='#1a2037';
      for(let wy=FLOOR-h+17;wy<FLOOR-15;wy+=19)for(let wx=x+9;wx<x+49;wx+=13){ if(((wx+wy+i*7)%4)!==0){ctx.fillStyle=(i%4===0?'#ff5b7d':'#4fdaff');ctx.globalAlpha=.12+Math.sin(t*2+i+wy)*.04;ctx.fillRect(wx,wy,3,5);ctx.globalAlpha=1;ctx.fillStyle='#1a2037';}}
    }
    // distant neon signage
    ctx.save(); ctx.globalAlpha=.28; ctx.shadowBlur=18; ctx.shadowColor='#4ccfff'; ctx.strokeStyle='#4ccfff'; ctx.lineWidth=1; ctx.strokeRect(153,242,89,37); ctx.font='700 10px sans-serif';ctx.fillStyle='#70dfff';ctx.fillText('NEO // 09',165,265);ctx.shadowColor='#ff4c79';ctx.strokeStyle='#ff4c79';ctx.strokeRect(751,214,96,51);ctx.fillStyle='#ff7d9e';ctx.fillText('FIGHT',774,244);ctx.restore();
    // floor horizon, beams
    const floorGrad=ctx.createLinearGradient(0,FLOOR-15,0,H);floorGrad.addColorStop(0,'#25283d');floorGrad.addColorStop(.28,'#171c30');floorGrad.addColorStop(1,'#0a0d19');ctx.fillStyle=floorGrad;ctx.fillRect(0,FLOOR-15,W,H-FLOOR+15);
    ctx.strokeStyle='#52617d';ctx.globalAlpha=.24;ctx.lineWidth=1;ctx.beginPath();ctx.moveTo(0,FLOOR);ctx.lineTo(W,FLOOR);ctx.stroke();
    for(let i=-12;i<=12;i++){ctx.beginPath();ctx.moveTo(500+i*27,FLOOR);ctx.lineTo(500+i*93,H);ctx.stroke();}
    for(let y=FLOOR+20;y<H;y+=Math.pow((y-FLOOR)/30,1.5)+13){ctx.beginPath();ctx.moveTo(0,y);ctx.lineTo(W,y);ctx.stroke();}
    ctx.globalAlpha=1;
    // subtle spotlights
    for (const [x,c] of [[230,'#48cfff'],[775,'#ff4b78']]){const g=ctx.createRadialGradient(x,0,8,x,FLOOR,310);g.addColorStop(0,c+'20');g.addColorStop(1,c+'00');ctx.fillStyle=g;ctx.fillRect(x-300,0,600,FLOOR);}
  }
  function drawFighter(f,t) {
    const airborne=FLOOR-f.y, moving=Math.abs(f.vx)>1.3&&!f.attack, walk=Math.sin(t*13+f.id)*Math.min(1,Math.abs(f.vx)/3.2);
    const lean=f.hitstun>0?-f.face*.25: f.attack==='heavy'?.20:0, scale=1;
    const x=f.x,y=f.y, face=f.face, c=f.color;
    // floor shadow
    ctx.save();ctx.globalAlpha=Math.max(.13,.34-airborne/350);ctx.fillStyle='#02040b';ctx.beginPath();ctx.ellipse(x,FLOOR+3,27-airborne*.025,7-airborne*.012,0,0,Math.PI*2);ctx.fill();ctx.restore();
    ctx.save(); ctx.translate(x,y); ctx.scale(face,1);
    if(f.invuln>0&&Math.floor(t*22)%2===0)ctx.globalAlpha=.4;
    // glow aura
    ctx.shadowColor=f.glow;ctx.shadowBlur=f.attack==='special'?30:9;ctx.strokeStyle=c;ctx.lineCap='round';ctx.lineJoin='round';
    const headX=-lean*5, headY=-87;
    // back leg pose
    ctx.lineWidth=7;
    let backHipX=-5, backHipY=-42, backKneeX=-12+walk*7, backKneeY=-22, backFootX=-20+walk*10, backFootY=-3;
    let frontHipX=5, frontHipY=-42, frontKneeX=13-walk*8, frontKneeY=-22, frontFootX=20-walk*11, frontFootY=-3;
    if(f.attack==='heavy'&&f.attackTime>12){frontKneeX=30;frontKneeY=-40;frontFootX=53;frontFootY=-49;}
    else if(f.attack==='light'&&f.attackTime>8){frontKneeX=20;frontKneeY=-27;frontFootX=26;frontFootY=-13;}
    else if(!f.grounded){backKneeY=-18;backFootY=-27;frontKneeY=-28;frontFootY=-11;}
    ctx.beginPath();ctx.moveTo(backHipX,backHipY);ctx.lineTo(backKneeX,backKneeY);ctx.lineTo(backFootX,backFootY);ctx.stroke();
    ctx.beginPath();ctx.moveTo(frontHipX,frontHipY);ctx.lineTo(frontKneeX,frontKneeY);ctx.lineTo(frontFootX,frontFootY);ctx.stroke();
    // torso / belt
    ctx.lineWidth=10;ctx.beginPath();ctx.moveTo(-lean*3,-76);ctx.lineTo(lean*4,-43);ctx.stroke();
    ctx.lineWidth=4;ctx.strokeStyle='#eaf8ff';ctx.globalAlpha=.66;ctx.beginPath();ctx.moveTo(-9,-42);ctx.lineTo(10,-42);ctx.stroke();ctx.globalAlpha=1;ctx.strokeStyle=c;
    // head
    ctx.lineWidth=4;ctx.beginPath();ctx.arc(headX,headY,11,0,Math.PI*2);ctx.stroke();
    ctx.fillStyle=c;ctx.shadowBlur=12;ctx.fillRect(headX+4,-90,5,2);
    // arm positions and punch
    let shoulderX=3, shoulderY=-68, foreX=-9, foreY=-54, handX=-14, handY=-51;
    let leadShoulderX=4,leadShoulderY=-68,leadElbowX=17,leadElbowY=-61,leadHandX=21,leadHandY=-53;
    if(f.block){leadElbowX=17;leadElbowY=-79;leadHandX=9;leadHandY=-91;foreX=-10;foreY=-74;handX=-7;handY=-84;}
    if(f.attack==='light'&&f.attackTime>7){leadElbowX=34;leadElbowY=-70;leadHandX=58;leadHandY=-73;}
    if(f.attack==='heavy'&&f.attackTime>10){leadElbowX=21;leadElbowY=-81;leadHandX=48;leadHandY=-85;}
    if(!f.grounded){leadElbowY=-69;leadHandY=-61;}
    if(f.attack==='special'){leadElbowX=29;leadElbowY=-66;leadHandX=67;leadHandY=-65;}
    ctx.lineWidth=7;ctx.beginPath();ctx.moveTo(shoulderX,shoulderY);ctx.lineTo(foreX,foreY);ctx.lineTo(handX,handY);ctx.stroke();
    ctx.beginPath();ctx.moveTo(leadShoulderX,leadShoulderY);ctx.lineTo(leadElbowX,leadElbowY);ctx.lineTo(leadHandX,leadHandY);ctx.stroke();
    ctx.fillStyle=c;ctx.shadowBlur=14;ctx.beginPath();ctx.arc(handX,handY,4,0,Math.PI*2);ctx.fill();ctx.beginPath();ctx.arc(leadHandX,leadHandY,5,0,Math.PI*2);ctx.fill();
    // special energy streak
    if(f.attack==='special'){ctx.globalAlpha=.7;ctx.lineWidth=18;ctx.strokeStyle=c;ctx.shadowBlur=28;ctx.beginPath();ctx.moveTo(36,-67);ctx.lineTo(119,-66);ctx.stroke();ctx.globalAlpha=.35;ctx.lineWidth=30;ctx.beginPath();ctx.moveTo(45,-67);ctx.lineTo(117,-66);ctx.stroke();}
    // signature shoulder stripe
    ctx.globalAlpha=.9;ctx.lineWidth=2;ctx.strokeStyle='#f5fbff';ctx.beginPath();ctx.moveTo(-3,-72);ctx.lineTo(8,-70);ctx.stroke();ctx.globalAlpha=1;
    ctx.restore();
    // light spill on ground
    ctx.save();ctx.globalAlpha=.18;const glow=ctx.createRadialGradient(x,FLOOR,1,x,FLOOR,50);glow.addColorStop(0,c);glow.addColorStop(1,c+'00');ctx.fillStyle=glow;ctx.fillRect(x-50,FLOOR-8,100,30);ctx.restore();
  }
  function draw(t) {
    ctx.save(); if(shake>0)ctx.translate((Math.random()-.5)*shake,(Math.random()-.5)*shake);
    drawBackground(t);
    if(p1&&p2){
      // glowing attack range flares
      if(p1.attack==='special'||p2.attack==='special'){ctx.globalAlpha=.08;ctx.fillStyle=p1.attack==='special'?p1.color:p2.color;ctx.fillRect(0,0,W,H);ctx.globalAlpha=1;}
      drawFighter(p1,t);drawFighter(p2,t);
    }
    // particles
    for(const p of particles){ctx.globalAlpha=Math.min(1,p.life/15);ctx.fillStyle=p.color;ctx.shadowColor=p.color;ctx.shadowBlur=9;ctx.fillRect(p.x,p.y,p.size,p.size);}
    ctx.shadowBlur=0;ctx.globalAlpha=1;
    for(const s of sparks){ctx.save();ctx.globalAlpha=s.life/18;ctx.strokeStyle=s.color;ctx.lineWidth=2;ctx.shadowColor=s.color;ctx.shadowBlur=14;for(let i=0;i<5;i++){const a=i*Math.PI*2/5;ctx.beginPath();ctx.moveTo(s.x,s.y);ctx.lineTo(s.x+Math.cos(a)*s.life*1.1,s.y+Math.sin(a)*s.life*1.1);ctx.stroke();}ctx.restore();}
    // scanline shimmer
    ctx.globalAlpha=.035;ctx.fillStyle='#d6e5ff';for(let y=(t*17)%4;y<H;y+=4)ctx.fillRect(0,y,W,1);ctx.globalAlpha=1;
    ctx.restore();
  }
  function frame(now) {
    const dt = lastTime ? (now-lastTime)/1000 : 0; lastTime=now;
    update(dt); draw(now/1000); requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
})();
