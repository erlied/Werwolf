import type { Modifier } from '@dnd-kit/core';

/** Ziehen nur senkrecht erlauben */
export const restrictToVerticalAxis: Modifier = ({ transform }) => ({ ...transform, x: 0 });
