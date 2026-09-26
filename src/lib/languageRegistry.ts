export type LanguageRollout = 'live' | 'planned'

export type GlobalLanguage = {
  code: string
  bcp47: string
  name: string
  nativeName: string
  dir: 'ltr' | 'rtl'
  script: string
  rollout: LanguageRollout
  priority: 1 | 2 | 3
}

const entries = [
  ['en','en','English','English','ltr','Latn','live',1],
  ['zh','zh','Chinese','中文','ltr','Hans','live',1],
  ['es','es','Spanish','Español','ltr','Latn','live',1],
  ['hi','hi','Hindi','हिन्दी','ltr','Deva','live',1],
  ['ar','ar','Arabic','العربية','rtl','Arab','live',1],
  ['fr','fr','French','Français','ltr','Latn','live',1],
  ['pt','pt','Portuguese','Português','ltr','Latn','live',1],
  ['bn','bn','Bengali','বাংলা','ltr','Beng','planned',1],
  ['ru','ru','Russian','Русский','ltr','Cyrl','planned',1],
  ['id','id','Indonesian','Bahasa Indonesia','ltr','Latn','planned',1],
  ['ur','ur','Urdu','اردو','rtl','Arab','planned',1],
  ['de','de','German','Deutsch','ltr','Latn','planned',1],
  ['ja','ja','Japanese','日本語','ltr','Jpan','planned',1],
  ['ko','ko','Korean','한국어','ltr','Kore','planned',1],
  ['vi','vi','Vietnamese','Tiếng Việt','ltr','Latn','planned',1],
  ['tr','tr','Turkish','Türkçe','ltr','Latn','planned',2],
  ['it','it','Italian','Italiano','ltr','Latn','planned',2],
  ['fa','fa','Persian','فارسی','rtl','Arab','planned',2],
  ['mr','mr','Marathi','मराठी','ltr','Deva','planned',2],
  ['te','te','Telugu','తెలుగు','ltr','Telu','planned',2],
  ['ta','ta','Tamil','தமிழ்','ltr','Taml','planned',2],
  ['yo','yo','Yoruba','Èdè Yorùbá','ltr','Latn','live',2],
  ['ha','ha','Hausa','Harshen Hausa','ltr','Latn','live',2],
  ['ig','ig','Igbo','Asụsụ Igbo','ltr','Latn','live',2],
  ['sw','sw','Swahili','Kiswahili','ltr','Latn','planned',2],
  ['pcm','pcm','Nigerian Pidgin','Naijá Pidgin','ltr','Latn','planned',2],
  ['pa','pa','Punjabi','ਪੰਜਾਬੀ','ltr','Guru','planned',2],
  ['fil','fil','Filipino','Filipino','ltr','Latn','planned',2],
  ['th','th','Thai','ไทย','ltr','Thai','planned',2],
  ['ms','ms','Malay','Bahasa Melayu','ltr','Latn','planned',2],
  ['gu','gu','Gujarati','ગુજરાતી','ltr','Gujr','planned',2],
  ['uk','uk','Ukrainian','Українська','ltr','Cyrl','planned',2],
  ['nl','nl','Dutch','Nederlands','ltr','Latn','planned',3],
  ['pl','pl','Polish','Polski','ltr','Latn','planned',3],
  ['cs','cs','Czech','Čeština','ltr','Latn','planned',3],
  ['ro','ro','Romanian','Română','ltr','Latn','planned',3],
  ['el','el','Greek','Ελληνικά','ltr','Grek','planned',3],
  ['sv','sv','Swedish','Svenska','ltr','Latn','planned',3],
  ['da','da','Danish','Dansk','ltr','Latn','planned',3],
  ['fi','fi','Finnish','Suomi','ltr','Latn','planned',3],
  ['no','no','Norwegian','Norsk','ltr','Latn','planned',3],
  ['he','he','Hebrew','עברית','rtl','Hebr','planned',3],
] as const

export const GLOBAL_LANGUAGE_REGISTRY: readonly GlobalLanguage[] = entries.map(
  ([code, bcp47, name, nativeName, dir, script, rollout, priority]) =>
    ({ code, bcp47, name, nativeName, dir, script, rollout, priority })
)

export const GLOBAL_LANGUAGE_TARGET = 40
export const LIVE_LANGUAGE_CODES = GLOBAL_LANGUAGE_REGISTRY.filter((l) => l.rollout === 'live').map((l) => l.code)
export const PLANNED_LANGUAGE_CODES = GLOBAL_LANGUAGE_REGISTRY.filter((l) => l.rollout === 'planned').map((l) => l.code)

export type RegionalLocale = { locale: string; language: string; region: string; fallback: string }

export const REGIONAL_LOCALES: readonly RegionalLocale[] = [
  { locale:'en-NG', language:'en', region:'NG', fallback:'en' },
  { locale:'en-US', language:'en', region:'US', fallback:'en' },
  { locale:'en-GB', language:'en', region:'GB', fallback:'en' },
  { locale:'en-IN', language:'en', region:'IN', fallback:'en' },
  { locale:'en-AU', language:'en', region:'AU', fallback:'en' },
  { locale:'fr-FR', language:'fr', region:'FR', fallback:'fr' },
  { locale:'fr-CA', language:'fr', region:'CA', fallback:'fr' },
  { locale:'es-ES', language:'es', region:'ES', fallback:'es' },
  { locale:'es-MX', language:'es', region:'MX', fallback:'es' },
  { locale:'es-419', language:'es', region:'419', fallback:'es' },
  { locale:'pt-BR', language:'pt', region:'BR', fallback:'pt' },
  { locale:'pt-PT', language:'pt', region:'PT', fallback:'pt' },
  { locale:'ar-SA', language:'ar', region:'SA', fallback:'ar' },
  { locale:'ar-EG', language:'ar', region:'EG', fallback:'ar' },
  { locale:'ar-AE', language:'ar', region:'AE', fallback:'ar' },
  { locale:'zh-CN', language:'zh', region:'CN', fallback:'zh' },
  { locale:'zh-TW', language:'zh', region:'TW', fallback:'zh' },
  { locale:'hi-IN', language:'hi', region:'IN', fallback:'hi' },
]

export function getLanguage(code: string) {
  return GLOBAL_LANGUAGE_REGISTRY.find((language) => language.code === code)
}

export function isSupportedLanguage(code: string) {
  return GLOBAL_LANGUAGE_REGISTRY.some((language) => language.code === code)
}

export function resolveLanguageForLocale(locale: string) {
  const exact = REGIONAL_LOCALES.find((item) => item.locale.toLowerCase() === locale.toLowerCase())
  return exact?.language ?? locale.split('-')[0].toLowerCase()
}
