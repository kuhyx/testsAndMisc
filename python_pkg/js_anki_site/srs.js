// Spaced repetition: pure functions over {cardId: {due, days}}.
export const DAY = 86400000;
const AGAIN_DELAY = 60000;

export function grade(previous, answer, now) {
  const days = previous?.days ?? 0;
  if (answer === "again") return { days: 0, due: now + AGAIN_DELAY };
  const next =
    answer === "easy" ? Math.max(4, days * 4) : Math.max(1, days * 2);
  return { days: next, due: now + next * DAY };
}

// Due cards first, then new ones, then missed ones still waiting their minute.
export function nextCard(cards, progress, now) {
  const due = cards
    .filter((card) => progress[card.id]?.due <= now)
    .sort((a, b) => progress[a.id].due - progress[b.id].due);
  return (
    due[0] ??
    cards.find((card) => !progress[card.id]) ??
    cards.find((card) => progress[card.id].days === 0) ??
    null
  );
}

export function counts(cards, progress, now) {
  const result = { due: 0, fresh: 0, learned: 0 };
  for (const card of cards) {
    const state = progress[card.id];
    if (!state) result.fresh += 1;
    else if (state.due <= now || state.days === 0) result.due += 1;
    else result.learned += 1;
  }
  return result;
}
