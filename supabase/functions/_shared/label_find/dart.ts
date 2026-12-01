// The label search was written, tuned and its models trained in Dart, and
// a tie broken another way lists other drinks: the sort here is Dart's own
// (an insertion sort up to 33 items, a dual-pivot quicksort above, neither
// stable), numbers compare and round as Dart's, and text is lowered as
// Dart lowers it.

/**
 * Dart's `toLowerCase()`, which maps each character alone: "İ" is "i" and
 * "Σ" is "σ" wherever it stands, where JavaScript writes "i̇" and a final
 * "ς".
 */
export function dartLower(text: string): string {
  return text.replace(/[İΣ]/g, (char) => char === "İ" ? "i" : "σ")
    .toLowerCase();
}

/** `a.compareTo(b)` of two Dart doubles: -0 before 0, NaN after all. */
export function compareNum(a: number, b: number): number {
  if (a < b) return -1;
  if (a > b) return 1;
  if (a === b) {
    if (a === 0) {
      const aNegative = Object.is(a, -0);
      const bNegative = Object.is(b, -0);
      if (aNegative === bNegative) return 0;
      return aNegative ? -1 : 1;
    }
    return 0;
  }
  if (Number.isNaN(a)) return Number.isNaN(b) ? 0 : 1;
  return -1;
}

/** `a.compareTo(b)` of two Dart strings: by UTF-16 code unit. */
export function compareText(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/** Dart's `round()`: half away from zero. */
export function dartRound(value: number): number {
  return value < 0 ? -Math.round(-value) : Math.round(value);
}

/** Dart's `List.sort`, in place. */
export function dartSort<T>(list: T[], compare: (a: T, b: T) => number): T[] {
  doSort(list, 0, list.length - 1, compare);
  return list;
}

const INSERTION_SORT_THRESHOLD = 32;

function doSort<T>(
  a: T[],
  left: number,
  right: number,
  compare: (a: T, b: T) => number,
): void {
  if (right - left <= INSERTION_SORT_THRESHOLD) {
    insertionSort(a, left, right, compare);
  } else {
    dualPivotQuicksort(a, left, right, compare);
  }
}

function insertionSort<T>(
  a: T[],
  left: number,
  right: number,
  compare: (a: T, b: T) => number,
): void {
  for (let i = left + 1; i <= right; i++) {
    const el = a[i];
    let j = i;
    while (j > left && compare(a[j - 1], el) > 0) {
      a[j] = a[j - 1];
      j--;
    }
    a[j] = el;
  }
}

function dualPivotQuicksort<T>(
  a: T[],
  left: number,
  right: number,
  compare: (a: T, b: T) => number,
): void {
  const sixth = Math.trunc((right - left + 1) / 6);
  const index1 = left + sixth;
  const index5 = right - sixth;
  const index3 = Math.trunc((left + right) / 2);
  const index2 = index3 - sixth;
  const index4 = index3 + sixth;

  let el1 = a[index1];
  let el2 = a[index2];
  let el3 = a[index3];
  let el4 = a[index4];
  let el5 = a[index5];
  if (compare(el1, el2) > 0) [el1, el2] = [el2, el1];
  if (compare(el4, el5) > 0) [el4, el5] = [el5, el4];
  if (compare(el1, el3) > 0) [el1, el3] = [el3, el1];
  if (compare(el2, el3) > 0) [el2, el3] = [el3, el2];
  if (compare(el1, el4) > 0) [el1, el4] = [el4, el1];
  if (compare(el3, el4) > 0) [el3, el4] = [el4, el3];
  if (compare(el2, el5) > 0) [el2, el5] = [el5, el2];
  if (compare(el2, el3) > 0) [el2, el3] = [el3, el2];
  if (compare(el4, el5) > 0) [el4, el5] = [el5, el4];

  const pivot1 = el2;
  const pivot2 = el4;
  a[index1] = el1;
  a[index3] = el3;
  a[index5] = el5;
  a[index2] = a[left];
  a[index4] = a[right];

  let less = left + 1;
  let great = right - 1;
  const pivotsAreEqual = compare(pivot1, pivot2) === 0;
  if (pivotsAreEqual) {
    const pivot = pivot1;
    for (let k = less; k <= great; k++) {
      const ak = a[k];
      let comp = compare(ak, pivot);
      if (comp === 0) continue;
      if (comp < 0) {
        if (k !== less) {
          a[k] = a[less];
          a[less] = ak;
        }
        less++;
      } else {
        while (true) {
          comp = compare(a[great], pivot);
          if (comp > 0) {
            great--;
            continue;
          } else if (comp < 0) {
            a[k] = a[less];
            a[less++] = a[great];
            a[great--] = ak;
            break;
          } else {
            a[k] = a[great];
            a[great--] = ak;
            break;
          }
        }
      }
    }
  } else {
    for (let k = less; k <= great; k++) {
      const ak = a[k];
      const compPivot1 = compare(ak, pivot1);
      if (compPivot1 < 0) {
        if (k !== less) {
          a[k] = a[less];
          a[less] = ak;
        }
        less++;
      } else {
        const compPivot2 = compare(ak, pivot2);
        if (compPivot2 > 0) {
          while (true) {
            let comp = compare(a[great], pivot2);
            if (comp > 0) {
              great--;
              if (great < k) break;
              continue;
            } else {
              comp = compare(a[great], pivot1);
              if (comp < 0) {
                a[k] = a[less];
                a[less++] = a[great];
                a[great--] = ak;
              } else {
                a[k] = a[great];
                a[great--] = ak;
              }
              break;
            }
          }
        }
      }
    }
  }

  a[left] = a[less - 1];
  a[less - 1] = pivot1;
  a[right] = a[great + 1];
  a[great + 1] = pivot2;

  doSort(a, left, less - 2, compare);
  doSort(a, great + 2, right, compare);

  if (pivotsAreEqual) return;

  if (less < index1 && great > index5) {
    while (compare(a[less], pivot1) === 0) less++;
    while (compare(a[great], pivot2) === 0) great--;
    for (let k = less; k <= great; k++) {
      const ak = a[k];
      const compPivot1 = compare(ak, pivot1);
      if (compPivot1 === 0) {
        if (k !== less) {
          a[k] = a[less];
          a[less] = ak;
        }
        less++;
      } else {
        const compPivot2 = compare(ak, pivot2);
        if (compPivot2 === 0) {
          while (true) {
            let comp = compare(a[great], pivot2);
            if (comp === 0) {
              great--;
              if (great < k) break;
              continue;
            } else {
              comp = compare(a[great], pivot1);
              if (comp < 0) {
                a[k] = a[less];
                a[less++] = a[great];
                a[great--] = ak;
              } else {
                a[k] = a[great];
                a[great--] = ak;
              }
              break;
            }
          }
        }
      }
    }
    doSort(a, less, great, compare);
  } else {
    doSort(a, less, great, compare);
  }
}
