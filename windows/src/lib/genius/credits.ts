import type { AppLanguage } from '../i18n';
import terms from '../i18n/provider-terms.json';

const labels: Record<string, string> = terms.credits;
/** Genius credit names («Mastered At», «Label») in the app language. Unknown roles stay exactly as they came. */
export function creditLabel(raw: string, language: AppLanguage): string {
  const name = raw.trim().toLowerCase().replaceAll('’', "'").replaceAll(' & ', ' and ').replace(/\s+/g, ' ');
  return language === 'es' && Object.hasOwn(labels, name) ? labels[name] : raw.trim();
}
