"use strict";
const $ = (selector, within = document) => within.querySelector(selector);
const $$ = (selector, within = document) => Array.from(within.querySelectorAll(selector));

/* ---------- Motion ----------
   data-motion on <html> is the one switch: "on", "paused" (frozen mid-frame) or
   "reduced" (finished stills). The visitor's system setting picks the start, and the
   header button overrides it. */
const root = document.documentElement;
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const motionButton = $("#motion");
const loops = [];
const moving = () => root.dataset.motion === "on";
const still = () => root.dataset.motion === "reduced";

function label(button, playing, noun) {
  $("use", button).setAttribute("href", playing ? "#pause" : "#resume");
  $("span", button).textContent = (playing ? "Pause " : "Play ") + noun;
}
function setMotion(state) {
  root.dataset.motion = state;
  label(motionButton, moving(), "motion");
  refresh();
}
function refresh() {
  for (const loop of loops) loop.sync();
}

/* A story that advances by itself. The progress bar is its clock, so pausing the bar
   pauses the story. It waits while off screen, in a background tab or behind a dialog,
   and stops for good once the visitor takes over. */
function autoplay({ scene, button, noun, duration, bar, step, lead = duration, accompany = () => [] }) {
  let stopped = false;
  let first = true;
  let clock;
  let company = [];
  const loop = {
    get playing() { return !stopped && moving(); },
    sync() {
      label(button, loop.playing, noun);
      const run = loop.playing && !document.hidden && !$("dialog[open]") && !scene.classList.contains("asleep");
      if (run) {
        clock ??= start();
        for (const animation of [clock, ...company]) if (animation.playState === "paused") animation.play();
      } else {
        for (const animation of [clock, ...company]) if (animation?.playState === "running") animation.pause();
      }
    },
    stop() {
      stopped = true;
      clock?.cancel();
      clock = undefined;
      for (const animation of company) animation.finish();
      company = [];
      loop.sync();
    }
  };
  function start() {
    company = accompany();
    const animation = bar().animate([{ transform: "scaleX(0)" }, { transform: "scaleX(1)" }], first ? lead : duration);
    first = false;
    animation.onfinish = () => {
      step();
      clock = undefined;
      loop.sync();
    };
    return animation;
  }
  button.hidden = false;
  button.addEventListener("click", () => {
    if (loop.playing) return loop.stop();
    stopped = false;
    step();
    if (moving()) loop.sync(); else setMotion("on");
  });
  loops.push(loop);
  return loop;
}

const onScreen = new IntersectionObserver(entries => {
  for (const entry of entries) entry.target.classList.toggle("asleep", !entry.isIntersecting);
  refresh();
}, { threshold: .12 });
for (const scene of $$("[data-scene]")) {
  scene.classList.add("asleep");
  onScreen.observe(scene);
}
document.addEventListener("visibilitychange", refresh);
reduced.addEventListener("change", () => setMotion(reduced.matches ? "reduced" : "on"));
motionButton.addEventListener("click", () => setMotion(moving() ? (reduced.matches ? "reduced" : "paused") : "on"));
motionButton.hidden = false;

/* ---------- The finch ---------- */
for (const image of $$("img.finch")) {
  const bird = $("#live-finch").content.firstElementChild.cloneNode(true);
  bird.setAttribute("width", image.getAttribute("width") ?? "256");
  bird.setAttribute("height", image.getAttribute("height") ?? "256");
  image.replaceWith(bird);
}
function flap(perch, duration) {
  $(".wing", perch).animate(
    [{ transform: "rotate(-12deg)" }, { transform: "rotate(92deg)" }],
    { duration: 85, iterations: Math.max(2, 2 * Math.round(duration / 170)), direction: "alternate", easing: "ease-in-out" });
}
function hop(perch) {
  if (still() || perch.getAnimations().some(animation => animation.id === "flight")) return;
  flap(perch, 340);
  const jump = perch.animate([
    { transform: "none", easing: "ease-in" },
    { transform: "scale(1.08,.88)", offset: .16, easing: "cubic-bezier(.2,.7,.4,1)" },
    { transform: "translateY(-42%) rotate(-8deg)", offset: .5, easing: "cubic-bezier(.6,0,.8,.5)" },
    { transform: "scale(1.1,.86)", offset: .82, easing: "ease-out" },
    { transform: "none" }
  ], { duration: 560 });
  jump.id = "flight";
}
/* Fly in an arc from a previous on-screen position to where the layout now puts the bird. */
function fly(perch, from, duration = 640, ceiling = 58) {
  for (const animation of perch.getAnimations()) animation.cancel();
  if (still()) return;
  const to = perch.getBoundingClientRect();
  const dx = from.left - to.left;
  const dy = from.top - to.top;
  const distance = Math.hypot(dx, dy);
  if (distance < 6) return hop(perch);
  const lift = Math.min(ceiling, 26 + distance * .16);
  const facing = dx > 0 ? -1 : 1;
  const at = t => {
    const eased = t < .5 ? 2 * t * t : 1 - 2 * (1 - t) ** 2;
    return [dx * (1 - eased), dy * (1 - eased) - lift * 4 * t * (1 - t)];
  };
  const frames = [{ transform: `translate(${dx}px,${dy}px) scale(${facing * 1.08},.86)`, offset: 0 }];
  for (let i = 0; i <= 16; i++) {
    const [x, y] = at(i / 16);
    const tilt = facing * (-16 + 24 * i / 16);
    frames.push({ transform: `translate(${x}px,${y}px) rotate(${tilt}deg) scale(${facing},1)`, offset: .08 + .74 * i / 16 });
  }
  frames.push(
    { transform: `scale(${facing * 1.1},.84)`, offset: .88 },
    { transform: `scale(${facing},1.04)`, offset: .94 },
    { transform: "none", offset: 1 });
  // Clicks pass through a bird in flight to whatever it crosses.
  perch.animate(frames.map(frame => ({ ...frame, pointerEvents: "none" })), { duration }).id = "flight";
  flap(perch, duration * .8);
  return { at, to, duration };
}

/* ---------- Hero demo ---------- */
const demo = $("#demo");
const stage = $(".stage", demo);
const mascot = $(".mascot", stage);
const story = $("#story");
const controls = $$("[data-jump]", demo);
const editor = $("#edit");
const form = $("#edit-form");
const error = $("#edit-error");
const movie = $("#movie");
const video = $("video", movie);
const defaults = { modifier: "alt", coast: "S", notes: "N", ferry: "F" };
const stories = {
  notes: "Straight to your list.",
  ferry: "Now the ferry times. That’s one Safari window.",
  coast: "And this is another. Same app, its own key."
};
const names = { coast: "Coast", notes: "Notes", ferry: "Ferry" };
let shortcuts = defaults;
let stack = ["ferry", "notes", "coast"];
for (const [depth, id] of stack.entries()) $(`[data-id=${id}]`, stage).style.zIndex = depth + 1;

function dots({ at, to, duration }) {
  const area = stage.getBoundingClientRect();
  const marks = [];
  for (let i = 1; i < 11; i++) {
    const [x, y] = at(i / 11);
    const dot = document.createElementNS("http://www.w3.org/2000/svg", "circle");
    dot.setAttribute("cx", to.left - area.left + x + to.width / 2);
    dot.setAttribute("cy", to.top - area.top + y + to.height * .7);
    dot.setAttribute("r", 3);
    dot.animate([{ opacity: 0 }, { opacity: .85, offset: .2 }, { opacity: 0 }], { duration: 620, delay: duration * (.12 + .7 * i / 11) });
    marks.push(dot);
  }
  $(".hops", stage).replaceChildren(...marks);
}

function jump(id) {
  const target = $(`[data-id=${id}]`, stage);
  const changed = !target.classList.contains("front");
  for (const control of controls) control.setAttribute("aria-pressed", control.dataset.jump === id);
  story.textContent = stories[id];
  if (!changed) return hop(mascot);

  const previous = $(".front", stage);
  const from = mascot.getBoundingClientRect();
  const before = target.style.zIndex;
  previous.classList.remove("front");
  target.classList.add("front");
  stage.dataset.front = id;
  stack = [...stack.filter(item => item !== id), id];
  for (const [depth, item] of stack.entries()) $(`[data-id=${item}]`, stage).style.zIndex = depth + 1;
  if (still()) return;

  // Slide the window clear of the pile, then bring it over the top.
  for (const animation of target.getAnimations()) if (animation.id === "raise") animation.cancel();
  const side = target.offsetLeft + target.offsetWidth / 2 < previous.offsetLeft + previous.offsetWidth / 2 ? -1 : 1;
  target.animate([
    { transform: "scale(.955)", zIndex: before, easing: "cubic-bezier(.3,.6,.5,1)" },
    { transform: `translate(${side * 13}%,-3%) rotate(${side * 2.4}deg) scale(1)`, zIndex: before, offset: .36 },
    { transform: `translate(${side * 13}%,-3%) rotate(${side * 2.4}deg) scale(1)`, zIndex: 9, offset: .361, easing: "cubic-bezier(.3,.7,.2,1)" },
    { transform: "translate(0,0) scale(1.055)", zIndex: 9, offset: .78, easing: "ease-in-out" },
    { transform: "scale(1.035)", zIndex: 9 }
  ], { duration: 560 }).id = "raise";
  story.animate([{ opacity: 0, transform: "translateY(7px)" }, { opacity: 1, transform: "none" }], { duration: 380, easing: "ease-out" });
  const path = fly(mascot, from);
  if (path) dots(path);
}

/* Autoplay presses the keys the way a hand would: modifier, letter, release. */
const caps = control => $$("kbd", control);
let presses = [];
function release() {
  for (const timer of presses) clearTimeout(timer);
  presses = [];
  for (const cap of $$(".dock kbd", demo)) cap.classList.remove("down");
}
function press(id) {
  release();
  const [modifier, letter] = caps(controls.find(control => control.dataset.jump === id));
  if (still()) return jump(id);
  modifier.classList.add("down");
  presses = [
    setTimeout(() => letter.classList.add("down"), 130),
    setTimeout(() => jump(id), 210),
    setTimeout(release, 560)
  ];
}
const order = ["notes", "ferry", "coast"];
const show = autoplay({
  scene: $(".hero"), button: $("#play-demo"), noun: "demo", duration: 2800, lead: 1650,
  bar: () => $("#play-demo .progress"),
  step: () => press(order[(order.indexOf(stage.dataset.front) + 1) % order.length])
});

/* Anything the visitor does to the demo hands it over to them. */
function choose(id) {
  show.stop();
  release();
  const changed = stage.dataset.front !== id;
  jump(id);
  if (changed) $("#announcement").textContent = `${id === "notes" ? "Notes" : "Safari"}, ${names[id]} window in front.`;
}
for (const control of controls) {
  const id = control.dataset.jump;
  control.addEventListener("click", () => choose(id));
  const choice = document.createElement("label");
  choice.textContent = names[id];
  const select = document.createElement("select");
  select.name = id;
  for (const letter of "ABCDEFGHIJKLMNOPQRSTUVWXYZ") select.add(new Option(letter));
  choice.append(select);
  $("#letters", form).append(choice);
}
stage.addEventListener("click", event => {
  const target = event.target.closest("[data-id]");
  if (target) choose(target.dataset.id);
});

document.addEventListener("keydown", event => {
  if (event.repeat || event.isComposing || event.metaKey || event.shiftKey ||
      event.defaultPrevented || $("dialog[open]")) return;
  const rect = demo.getBoundingClientRect();
  if (rect.top >= window.innerHeight || rect.bottom <= 0) return;
  if (shortcuts.modifier === "alt" ? (!event.altKey || event.ctrlKey) : (!event.ctrlKey || event.altKey)) return;
  // Option produces alternate characters on macOS. Compare physical letter positions.
  const control = controls.find(item => event.code === "Key" + shortcuts[item.dataset.jump]);
  if (control) {
    event.preventDefault();
    choose(control.dataset.jump);
    for (const cap of caps(control)) cap.classList.add("down");
  }
});
document.addEventListener("keyup", () => { if (!show.playing) release(); });
window.addEventListener("blur", release);

function populate(values) {
  error.textContent = "";
  for (const [name, key] of Object.entries(values)) form.elements[name].value = key;
}
function open(dialog) {
  dialog.showModal();
  refresh();
}
$("#customize").addEventListener("click", () => {
  show.stop();
  release();
  populate(shortcuts);
  open(editor);
});
$("#reset").addEventListener("click", () => populate(defaults));
form.addEventListener("submit", event => {
  event.preventDefault();
  const next = Object.fromEntries(new FormData(form));
  const assigned = new Set(controls.map(control => next[control.dataset.jump]));
  if (assigned.size !== controls.length) {
    error.textContent = "Use a different letter for each window.";
    return;
  }
  shortcuts = next;
  for (const control of controls) {
    const [modifier, key] = caps(control);
    modifier.textContent = next.modifier === "alt" ? "⌥" : "⌃";
    key.textContent = next[control.dataset.jump];
    control.setAttribute("aria-keyshortcuts", (next.modifier === "alt" ? "Alt+" : "Control+") + key.textContent);
  }
  editor.close();
});

/* ---------- Dialogs ---------- */
$("#play-film").addEventListener("click", () => {
  open(movie);
  video.play().catch(() => {
    if (video.error) {
      movie.classList.add("failed");
      $("p", movie).hidden = false;
    }
  });
});
movie.addEventListener("close", () => video.pause());
for (const dialog of $$("dialog")) {
  $(".close", dialog).addEventListener("click", () => dialog.close());
  dialog.addEventListener("close", refresh);
}

/* ---------- App tour ---------- */
const frame = $(".frame");
const guide = $(".mascot", frame);
const tabs = $$("[data-screen]");
const screenPreview = $("#screen");
const enlarged = $("#enlarged");
const zoomArea = $(".zoom-area", enlarged);
/* Where the camera leans in on each screenshot, as a percentage of its size. */
const closeUps = { shortcuts: "97% 26%", keyboard: "97% 28%", behavior: "97% 22%" };

function lean() {
  const image = $("img:not([hidden])", screenPreview);
  image.style.transformOrigin = closeUps[frame.dataset.view];
  return [image.animate([
    { transform: "none" },
    { transform: "none", offset: .2, easing: "cubic-bezier(.5,0,.2,1)" },
    { transform: "scale(1.28)", offset: .42 },
    { transform: "scale(1.31)", offset: .78, easing: "cubic-bezier(.5,0,.2,1)" },
    { transform: "none" }
  ], 6200)];
}
function view(name) {
  if (frame.dataset.view === name) return;
  const from = guide.getBoundingClientRect();
  const index = tabs.findIndex(tab => tab.dataset.screen === name);
  const back = index < tabs.findIndex(tab => tab.dataset.screen === frame.dataset.view) ? -1 : 1;
  for (const tab of tabs) tab.setAttribute("aria-pressed", tab.dataset.screen === name);
  for (const caption of $$("[data-caption]")) caption.hidden = caption.dataset.caption !== name;
  for (const [i, image] of $$("img", screenPreview).entries()) {
    for (const animation of image.getAnimations()) animation.cancel();
    image.hidden = i !== index;
  }
  frame.dataset.view = name;
  fly(guide, from, 760);
  if (still()) return;
  screenPreview.animate([
    { transform: `translateX(${back * 5}%) rotateY(${back * -11}deg) scale(.96)`, opacity: .35 },
    { transform: "none", opacity: 1 }
  ], { duration: 620, easing: "cubic-bezier(.2,.8,.2,1)" });
}
const tour = autoplay({
  scene: $("#tour"), button: $("#play-tour"), noun: "tour", duration: 6400, accompany: lean,
  bar: () => $("[aria-pressed=true] .progress", $(".gallery")),
  step: () => view(tabs[(tabs.findIndex(tab => tab.dataset.screen === frame.dataset.view) + 1) % tabs.length].dataset.screen)
});
for (const tab of tabs) {
  tab.addEventListener("click", () => {
    tour.stop();
    view(tab.dataset.screen);
  });
}
screenPreview.addEventListener("click", () => {
  tour.stop();
  zoomArea.replaceChildren($("img:not([hidden])", screenPreview).cloneNode());
  zoomArea.scrollTo(0, 0);
  open(enlarged);
});

/* ---------- Small pleasures ---------- */
for (const perch of $$(".mascot")) perch.addEventListener("click", () => hop(perch));
for (const question of $$("details")) {
  question.addEventListener("toggle", () => { if (question.open) hop($(".ask .mascot")); });
}
if (matchMedia("(hover: hover) and (pointer: fine)").matches) {
  const hero = $(".hero");
  hero.addEventListener("pointermove", event => {
    if (!moving()) return;
    hero.style.setProperty("--x", (.5 - event.clientX / innerWidth).toFixed(3));
    hero.style.setProperty("--y", (.5 - event.clientY / innerHeight).toFixed(3));
  });
}

/* ---------- Opening ---------- */
setMotion(reduced.matches ? "reduced" : "on");
if (moving() && !document.hidden && scrollY < 80) {
  // Windows fan out from the middle while the finch leaves the headline for its perch.
  const middle = stage.offsetWidth / 2;
  for (const [index, item] of $$(".window", stage).entries()) {
    const shift = middle - item.offsetLeft - item.offsetWidth / 2;
    const rest = getComputedStyle(item).transform;
    item.animate([
      { transform: `translate(${shift * .8}px,90px) rotate(${shift * -.012}deg) scale(.8)`, opacity: 0 },
      { opacity: 1, offset: .35 },
      { transform: rest, opacity: 1 }
    ], { duration: 900, delay: 60 * index, easing: "cubic-bezier(.2,1.05,.3,1)", fill: "backwards" });
  }
  const headline = $("h1 em").getBoundingClientRect();
  const size = mascot.offsetWidth;
  fly(mascot, new DOMRect(Math.min(headline.right - size * .1, innerWidth - size * 1.1), headline.top + size * .1, size, size), 1250, 14);
}
