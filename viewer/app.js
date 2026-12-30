'use strict';

const $ = id => document.getElementById(id);
const video = document.querySelector('video');
const localeKey = 'golfLab.language';
let language = locales[0];
try {
  const stored = localStorage.getItem(localeKey);
  if (locales.includes(stored)) language = stored;
} catch { /* Use the default locale when storage is unavailable. */ }

function t(key, ...values) {
  return strings[key][locales.indexOf(language)].replace(/\{(\d+)\}/g, (_, n) => values[n]);
}

const scenes = {
  straight: ['M24 32Q19 14 24 5'],
  left: ['M24 32Q29 11 9 6'],
  right: ['M24 32Q19 11 39 6'],
  occlusion: ['M24 32Q21 26 21 23M22 13Q23 7 26 5', '<path d="M8 18h32" stroke-width="5" opacity=".5"/>'],
  clutter: ['M24 32Q18 14 26 5', '<path d="M11 16h.1M35 22h.1M32 12h.1" stroke-width="4"/>'],
  empty: ['M7 15Q24 39 41 15']
};
const finite = Number.isFinite;
const format = (n, unit, digits = 1) => finite(n) ? n.toFixed(digits) + unit : '—';
const hasPoint = frame => finite(frame.x) && finite(frame.y);
let data, frames, current, preview, animation, activeMark;
let source, pending, queued = false;
const videoSync = typeof video.requestVideoFrameCallback === 'function';

function makeMenu(cases) {
  for (const item of cases) {
    const [path, extras = ''] = scenes[item.scene];
    const ok = item.score.passed;
    const button = document.createElement('button');
    button.className = 'scene';
    button.innerHTML = `<svg class="icon" viewBox="0 0 48 38" aria-hidden="true">
      <path d="M6 32 18 8h12l12 24Z" opacity=".23" stroke-width="1"/>
      <path d="${path}"/>${extras}
      <circle cx="24" cy="32" r="2" fill="currentColor"/>
    </svg><span></span>
    <svg class="state ${ok ? '' : 'fail'}" viewBox="0 0 20 20" aria-hidden="true">
      <circle cx="10" cy="10" r="8" opacity=".32"/>
      <path d="${ok ? 'M6 10l3 3 5-6' : 'M10 6v4m0 3v.1'}"/>
    </svg>`;
    button.onclick = () => select(item, button);
    $('scenes').append(button);
  }
  $('scenes').firstElementChild.click();
}

// Build separate layers. The player's red line reads only the sealed prediction.
function prepareFrames(item) {
  const { truth, prediction, width } = item;
  let track = '', crosses = '', drawing = false;
  $('reference').replaceChildren();
  return truth.frames.map((ref, index) => {
    const pred = prediction.frames[index];
    const inWindow = finite(truth.impact) && ref.t >= truth.impact && ref.t <= truth.impact + 0.5;
    const visible = inWindow && ref.visible;
    const distance = visible && hasPoint(pred)
      ? Math.hypot(pred.x - ref.x, pred.y - ref.y) * 1080 / width : null;
    const state = !visible ? '' : !finite(distance) ? 'miss' : distance > 5 ? 'error' : 'hit';
    if (!track && hasPoint(pred) && prediction.origin) {
      track = 'M' + prediction.origin.join(' ');
      drawing = true;
    }
    if (hasPoint(pred)) track += (drawing ? 'L' : 'M') + pred.x + ' ' + pred.y;
    drawing = hasPoint(pred);
    let dot = null;
    if (ref.visible && hasPoint(ref)) {
      dot = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
      dot.setAttribute('cx', ref.x);
      dot.setAttribute('cy', ref.y);
      dot.setAttribute('r', 7);
      $('reference').append(dot);
    }
    if (state === 'miss' || state === 'error') {
      crosses += `M${ref.x - 10} ${ref.y - 10}l20 20m-20 0l20 -20`;
    }
    return { index, t: ref.t, pred, inWindow, state, distance, track, crosses, dot };
  });
}

function select(item, button) {
  video.pause();
  cancelSync();
  for (const node of $('scenes').children) node.setAttribute('aria-pressed', node === button);
  data = item;
  frames = prepareFrames(item);
  const { scene, fps, width, height, truth } = item;
  $('strip').replaceChildren();
  $('format').textContent = width + '×' + height + ' · ' + fps + ' FPS';
  $('overlay').setAttribute('viewBox', `0 0 ${width} ${height}`);
  $('scrub').max = frames.length - 1;
  $('duration').textContent = (frames.at(-1).t + 1 / fps).toFixed(3);
  $('impactMark').hidden = !finite(truth.impact);
  if (finite(truth.impact)) {
    const ratio = nearest(truth.impact) / (frames.length - 1);
    $('impactMark').style.left = `calc(${ratio * 100}% + ${6 - 14 * ratio}px)`;
  }
  queued = false;
  report();
  preview = true;
  const index = finite(truth.impact) ? nearest(truth.impact + .28) : Math.floor(frames.length / 2);
  draw(index);
  loadMovie(item.video);
  setButton();
}

async function loadMovie(filename) {
  setFailure(false);
  $('loading').hidden = false;
  pending?.abort();
  pending = new AbortController();
  const { signal } = pending;
  if (source) URL.revokeObjectURL(source);
  source = null;
  video.removeAttribute('src');
  video.load();
  // A local file supports seeking directly. On a basic HTTP server without
  // byte-range support a short in-memory blob lets us seek frame by frame.
  if (location.protocol === 'http:' || location.protocol === 'https:') {
    try {
      const response = await fetch(filename, { signal });
      if (!response.ok) throw new Error(response.statusText);
      const blob = await response.blob();
      if (signal.aborted) return;
      source = URL.createObjectURL(blob);
    } catch (error) {
      if (signal.aborted) return;
      showVideoError();
      return;
    }
  }
  video.src = source || filename;
  video.playbackRate = Number($('speed').value);
  video.onloadedmetadata = () => {
    if (signal.aborted) return;
    if (video.paused) setPosition(current);
    if (queued) {
      queued = false;
      toggle();
    }
  };
}

function report() {
  const { truth, prediction, score } = data;
  const empty = !finite(truth.impact);
  const triggers = prediction.hits ?? (finite(prediction.impact) ? [prediction.impact] : []);
  const delta = empty || !triggers.length ? null :
    Math.min(...triggers.map(t => Math.abs(t - truth.impact))) * 1000;
  const output = frames.find(f => hasPoint(f.pred));
  $('sceneName').textContent = t(data.scene) + ' · ' + t(truth.night ? 'night' : 'day');
  $('result').textContent = t(score.passed ? 'pass' : 'fail');
  $('result').classList.toggle('fail', !score.passed);
  $('metric').textContent = t(empty ? 'emptyTrial' : 'coverage');
  $('value').classList.toggle('empty', empty);
  if (empty) {
    $('value').textContent = t(score.passed ? 'noFalse' : 'falseAlarm');
    $('threshold').textContent = t('counts', triggers.length, frames.filter(f => hasPoint(f.pred)).length);
  } else {
    $('value').textContent = finite(score.coverage) ? (100 * score.coverage).toFixed(1) : '—';
    if (finite(score.coverage)) $('value').insertAdjacentHTML('beforeend', '<span class="unit">%</span>');
    $('threshold').textContent = t('threshold');
  }
  $('distribution').hidden = empty;
  const count = state => frames.filter(f => f.state === state).length;
  $('hits').textContent = count('hit');
  $('misses').textContent = count('miss');
  $('errors').textContent = count('error');
  $('delta').textContent = empty ? '—' : finite(delta) ? format(delta, ' ms') : t('undetected');
  $('p95').textContent = format(score.p95, ' px', 2);
  for (const [key, unit] of [['speed', ' m/s'], ['angle', '°'], ['carry', t('yards')]]) {
    $(key+'Estimate').textContent = format(data.estimate?.[key], unit);
    $(key+'Truth').textContent = format(truth[key], unit);
  }
  $('modelNote').textContent = t(empty ? 'noShot' : data.estimate ? 'model' : 'noEstimate');
  for (const frame of frames.filter(f => f.inWindow)) {
    if (!frame.mark) {
      frame.mark = document.createElement('button');
      frame.mark.className = frame.state;
      frame.mark.onclick = () => seek(frame.index);
      $('strip').append(frame.mark);
    }
    frame.mark.title = t('frame', frame.index + 1) + ' · ' + t(frame.state || 'invisible');
    frame.mark.setAttribute('aria-label', frame.mark.title);
  }

  // Only visible, paired observations have a finite position error.
  const peak = frames.reduce((best, f) =>
    finite(f.distance) && (!best || f.distance > best.distance) ? f : best, null);
  $('peak').hidden = !peak;
  if (peak) {
    $('peak').textContent = t('peak') + ' · ' + format(peak.distance, ' px', 2) + ' · #' + (peak.index + 1);
    $('peak').onclick = () => {
      $('showTruth').checked = $('showPath').checked = true;
      seek(peak.index);
      video.scrollIntoView({ block: 'nearest' });
    };
  }
  const first = frames.find(f => f.state === 'miss' || f.state === 'error');
  let target = 0, reason = '';
  if (empty) {
    if (!score.passed) {
      reason = t('firstFalse');
      target = Math.min(output?.index ?? Infinity, ...triggers.map(nearest));
    }
  } else if (!finite(delta) || delta > 100 || triggers.length > 1) {
    reason = !triggers.length ? t('undetected') : t(triggers.length > 1 ? 'repeated' : 'late');
    target = nearest(triggers.length > 1 ? triggers[1] : truth.impact);
  } else if (first) {
    reason = t(first.state === 'miss' ? 'firstMiss' : 'firstError');
    target = first.index;
  } else target = nearest(truth.impact);
  $('locate').classList.toggle('problem', !!reason);
  $('locate').textContent = reason ? t('locate', reason, t('frame', target + 1)) : t(empty ? 'replay' : 'impact');
  $('locate').onclick = () => {
    if (reason) {
      $('showErrors').checked = true;
      $('showTruth').checked = true;
    }
    seek(target);
    if (empty && !reason) toggle();
    if (window.innerWidth <= 730) video.scrollIntoView({ block: 'center' });
  };
}

// Use the frame PTS while playing. A seek lands just inside the selected
// frame, avoiding rounding to the previous sample in the MP4 time base.
function nearest(seconds) {
  let index = 0;
  while (index + 1 < frames.length && (frames[index].t + frames[index + 1].t) / 2 <= seconds) index++;
  return index;
}
function setPosition(index) {
  video.currentTime = frames[index].t + .25 / data.fps;
}
function draw(index) {
  current = index;
  const f = frames[index];
  $('scrub').value = index;
  $('scrub').style.setProperty('--position', (100 * index / (frames.length - 1)) + '%');
  $('time').textContent = f.t.toFixed(3);
  $('frame').textContent = '#' + String(index + 1).padStart(3, '0');
  $('path').setAttribute('d', $('showPath').checked ? f.track : '');
  $('ball').style.display = $('showPath').checked && hasPoint(f.pred) ? '' : 'none';
  if (hasPoint(f.pred)) {
    $('ball').setAttribute('cx', f.pred.x);
    $('ball').setAttribute('cy', f.pred.y);
  }
  $('reference').style.display = $('showTruth').checked ? '' : 'none';
  if ($('showTruth').checked) {
    for (const frame of frames) {
      if (frame.dot) frame.dot.style.display = frame.index <= index ? '' : 'none';
    }
  }
  $('mistakes').setAttribute('d', $('showErrors').checked ? f.crosses : '');
  activeMark?.classList.remove('active');
  activeMark = f.mark;
  activeMark?.classList.add('active');
  $('observation').textContent = f.inWindow ?
    t(f.state || 'invisible') + (finite(f.distance) ? ' · ' + format(f.distance, ' px', 2) : '') : '';
}
function seek(index) {
  if (!$('videoError').hidden) return;
  queued = false;
  video.pause();
  setButton();
  preview = false;
  index = Math.max(0, Math.min(index, frames.length - 1));
  if (video.readyState) setPosition(index);
  draw(index);
}
function setButton() {
  const paused = video.paused && !queued;
  const label = t(!$('videoError').hidden ? 'retry' : paused ? 'play' : 'pause');
  $('play').setAttribute('aria-label', label);
  $('play').title = label + ' (' + t('space') + ')';
  $('playIcon').setAttribute('d', paused ? 'M6 3 20 12 6 21Z' : 'M5 4h5v16H5ZM14 4h5v16h-5Z');
}
function toggle() {
  if (!$('videoError').hidden) return $('retry').click();
  if (!video.readyState) {
    queued = !queued;
    setButton();
    return;
  }
  if (!video.paused) return video.pause();
  if (preview || current === frames.length - 1) seek(0);
  const request = pending;
  video.play().catch(error => {
    if (request !== pending) return;
    if (error.name !== 'AbortError') showVideoError();
  });
}
$('retry').onclick = event => {
  event.stopPropagation();
  loadMovie(data.video);
  $('play').focus({ preventScroll: true });
};
function setFailure(failed) {
  $('videoError').hidden = !failed;
  for (const id of ['back', 'forward', 'scrub', 'peak', 'locate']) $(id).disabled = failed;
  $('strip').inert = failed;
  setButton();
}
function showVideoError() {
  queued = false;
  $('loading').hidden = true;
  setFailure(true);
}
function sync() {
  if (video.paused) return;
  if (videoSync) {
    animation = video.requestVideoFrameCallback((_, frame) => {
      draw(nearest(frame.mediaTime));
      sync();
    });
  } else {
    animation = requestAnimationFrame(() => {
      draw(nearest(video.currentTime));
      sync();
    });
  }
}
function cancelSync() {
  if (animation !== undefined) {
    if (videoSync) video.cancelVideoFrameCallback(animation);
    else cancelAnimationFrame(animation);
    animation = undefined;
  }
}

video.onplay = () => { cancelSync(); sync(); setButton(); };
video.onpause = () => {
  cancelSync();
  setButton();
  if (video.ended) draw(frames.length - 1);
  else if (!video.seeking && video.readyState >= 2) setPosition(current);
};
video.onerror = showVideoError;
video.onloadeddata = video.onseeked = () => { $('loading').hidden = true; };
$('play').onclick = document.querySelector('.stage').onclick = toggle;
$('back').onclick = () => seek(current - 1);
$('forward').onclick = () => seek(current + 1);
$('scrub').oninput = event => seek(Number(event.target.value));
$('speed').onchange = event => { video.playbackRate = Number(event.target.value); };
for (const id of ['showPath', 'showTruth', 'showErrors']) $(id).onchange = () => draw(current);
$('help').onclick = () => { queued = false; setButton(); video.pause(); $('guide').closest('dialog').showModal(); };
document.onkeydown = event => {
  if (!$('languages').hidden || !data || event.altKey || event.ctrlKey || event.metaKey || document.querySelector('dialog[open]')) return;
  if (event.target.matches('select, input')) return;
  if (event.key === ' ' && event.target.matches('button:focus-visible')) return;
  if (event.key === ' ') toggle();
  else if (event.key === 'ArrowLeft') seek(current - 1);
  else if (event.key === 'ArrowRight') seek(current + 1);
  else return;
  event.preventDefault();
};

if (window.CASES?.length) {
  document.querySelector('main').hidden = false;
  makeMenu(window.CASES);
} else {
  $('notice').textContent = t('dataError');
  $('notice').hidden = false;
}

const DEFAULT_TRACK = 'A';

function setupSound() {
  const storageKey = 'golfLab.sound.v1';
  const settings = { muted: true, track: DEFAULT_TRACK, music: 32, ambient: 20 };
  try {
    const saved = JSON.parse(localStorage.getItem(storageKey));
    if (saved) {
      settings.muted = saved.muted !== false;
      if (['A', 'B', 'C', 'D', 'E'].includes(saved.track)) settings.track = saved.track;
      for (const key of ['music', 'ambient']) {
        if (finite(saved[key]) && saved[key] >= 0 && saved[key] <= 100) settings[key] = saved[key];
      }
    }
  } catch { /* Private browsing may disable storage. */ }

  const channels = ['music', 'ambient'].map(key => {
    const audio = new Audio();
    audio.loop = true;
    audio.preload = 'none';
    return { key, audio };
  });
  let warning;
  let context, unlocked = false;

  // iOS can expose read-only media volume. Use a separate gain node per
  // channel there, keeping normal file-based playback on other platforms.
  function setVolume(channel) {
    const value = settings[channel.key] / 100;
    if (!channel.gain) {
      try { channel.audio.volume = value; } catch { /* try Web Audio below */ }
      if (Math.abs(channel.audio.volume - value) < .001) return;
      const AudioEngine = window.AudioContext || window.webkitAudioContext;
      if (!context) context = new AudioEngine();
      channel.gain = context.createGain();
      context.createMediaElementSource(channel.audio).connect(channel.gain).connect(context.destination);
    }
    if (context.state === 'suspended') context.resume().catch(() => warn(channel));
    channel.gain.gain.value = value;
  }

  function warn(channel) {
    if (settings.muted || !settings[channel.key] || document.hidden) return;
    warning = channel.key;
    labels();
    $('soundInfo').classList.add('warning');
    if (!document.querySelector('dialog[open]')) $('soundDialog').showModal();
  }

  function labels() {
    const active = unlocked && !settings.muted;
    const label = t(active ? 'mute' : 'enableSound');
    $('mute').title = $('soundToggle').textContent = label;
    $('mute').setAttribute('aria-label', label);
    $('mute').classList.toggle('active', active);
    $('soundToggle').classList.toggle('active', active);
    $('soundInfo').textContent = warning ? t('soundError', t(warning)) :
      t(!settings.music && !settings.ambient ? 'silent' : 'soundHint');
  }

  function refresh() {
    const active = unlocked && !settings.muted;
    warning = null;
    labels();
    $('soundInfo').classList.remove('warning');
    $('track').value = settings.track;
    for (const channel of channels) {
      const { key, audio } = channel;
      $(key).value = settings[key];
      $(key + 'Level').textContent = settings[key] + '%';
      if (!active || document.hidden || settings[key] === 0) {
        audio.pause();
        continue;
      }
      const id = key === 'music' ? settings.track : 'F';
      if (channel.id !== id) {
        audio.pause();
        channel.id = id;
        audio.src = window.SOUNDS?.[id] || 'audio/' + id + '.mp3';
      }
      try {
        setVolume(channel);
        if (audio.paused) audio.play().catch(error => {
          if (error.name !== 'AbortError' && channel.id === id) warn(channel);
        });
      } catch { warn(channel); }
    }
  }

  function update(key, value) {
    settings[key] = value;
    unlocked = true;
    try { localStorage.setItem(storageKey, JSON.stringify(settings)); } catch { /* Session only. */ }
    refresh();
  }

  $('soundSettings').onclick = () => $('soundDialog').showModal();
  $('mute').onclick = $('soundToggle').onclick = () => update('muted', unlocked && !settings.muted);
  $('track').onchange = event => update('track', event.target.value);
  for (const { key } of channels) $(key).oninput = event => update(key, Number(event.target.value));
  // Restore sound only from a user gesture, never by autoplay on page load.
  document.addEventListener('click', function restore(event) {
    if (event.target.closest('#locale')) return;
    document.removeEventListener('click', restore);
    if (unlocked || settings.muted) return;
    unlocked = true;
    refresh();
  });
  document.addEventListener('visibilitychange', refresh);
  window.addEventListener('pagehide', () => channels.forEach(({audio}) => audio.pause()));
  window.addEventListener('pageshow', refresh);
  refresh();
  return labels;
}
const soundLabels = setupSound();
translatePage();

// Translate in place. Never reselect the clip, seek the video or restart audio.
function translatePage() {
  document.documentElement.lang = language;
  document.title = 'Golf Lab · ' + t('title');
  for (const node of document.querySelectorAll('[data-text]')) node.textContent = t(node.dataset.text);
  for (const node of document.querySelectorAll('[data-label]')) {
    node.setAttribute('aria-label', t(node.dataset.label));
  }
  for (const option of $('languages').children) {
    option.setAttribute('aria-pressed', option.lang === language);
  }
  $('language').title = t('language');
  $('back').title = t('previous') + ' (←)';
  $('forward').title = t('next') + ' (→)';
  soundLabels();
  setButton();
  if (!data) {
    $('notice').textContent = t('dataError');
    return;
  }
  $('total').textContent = t('count', window.CASES.length);
  window.CASES.forEach((item, index) => {
    const button = $('scenes').children[index];
    button.querySelector('span').textContent = t(item.scene);
    button.setAttribute('aria-label', t(item.scene) + ' · ' + t(item.score.passed ? 'pass' : 'fail'));
  });
  report();
  draw(current);
}

function showLanguages(open) {
  $('languages').hidden = !open;
  $('language').setAttribute('aria-expanded', open);
  if (open) $('languages').querySelector('[aria-pressed=true]').focus({ preventScroll:true });
}
$('language').onclick = () => showLanguages($('languages').hidden);
$('languages').onclick = event => {
  const option = event.target.closest('button[lang]');
  if (!option) return;
  language = option.lang;
  try { localStorage.setItem(localeKey, language); } catch { /* Session only. */ }
  translatePage();
  showLanguages(false);
  $('language').focus({ preventScroll:true });
};
$('locale').onkeydown = event => {
  if ($('languages').hidden) return;
  if (event.key === 'Escape') {
    showLanguages(false);
    $('language').focus();
  } else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
    const options = Array.from($('languages').children);
    const i = options.indexOf(document.activeElement);
    const step = event.key === 'ArrowDown' ? 1 : -1;
    options[(i + step + options.length) % options.length].focus();
  } else return;
  event.preventDefault();
  event.stopPropagation();
};
for (const action of ['pointerdown', 'focusin']) {
  document.addEventListener(action, event => {
    if (!$('languages').hidden && !event.target.closest('#locale')) showLanguages(false);
  });
}
