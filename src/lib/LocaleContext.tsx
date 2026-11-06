/**
 * AVENIZE INTERNATIONALIZATION (i18n) & LOCALE
 * 
 * Supports: English, Yoruba, Hausa, Igbo, French, Spanish, Arabic, Portuguese, Chinese, Hindi
 * 
 * Runtime foundation: language selection, persistence, direction and translation fallback.
 * Product coverage is expanded only when a complete catalog is available; untranslated keys safely fall back to English during development.
 */

import { createContext, useContext, useState, useEffect, useCallback, ReactNode } from 'react'
import { GLOBAL_LANGUAGE_REGISTRY, LIVE_LANGUAGE_CODES, REGIONAL_LOCALES } from './languageRegistry'
import { setActiveCurrency, setActiveLocale, setActiveTimeZone } from './localizationRuntime'
import { CURRENCY_CATALOG } from './currencyCatalog'

export type Language = {
  code: string
  name: string
  nativeName: string
  dir: 'ltr' | 'rtl'
  flag: string
}

export const LANGUAGES: Language[] = GLOBAL_LANGUAGE_REGISTRY
  .filter((language) => LIVE_LANGUAGE_CODES.includes(language.code))
  .map((language) => ({
    code: language.code,
    name: language.name,
    nativeName: language.nativeName,
    dir: language.dir,
    flag: language.code === 'en' ? '🇺🇸'
      : language.code === 'yo' || language.code === 'ha' || language.code === 'ig' ? '🇳🇬'
      : language.code === 'fr' ? '🇫🇷'
      : language.code === 'es' ? '🇪🇸'
      : language.code === 'ar' ? '🇸🇦'
      : language.code === 'pt' ? '🇵🇹'
      : language.code === 'zh' ? '🇨🇳'
      : language.code === 'hi' ? '🇮🇳'
      : '🌐',
  }))

type Locale = {
  language: string
  date_format: string
  time_format: string
  number_format: string
  currency_display: string
  timezone: string
  regional_locale: string
}

const DEFAULT_LOCALE: Locale = {
  language: 'en',
  date_format: 'YYYY-MM-DD',
  time_format: '24h',
  number_format: 'comma_dot',
  currency_display: 'symbol',
  timezone: 'Africa/Lagos',
  regional_locale: 'en-NG',
}

const LOCALE_STORAGE_KEY = 'avenize.locale'
const CURRENCY_STORAGE_KEY = 'avenize.currency'

function getBrowserDefaultLocale(): Locale {
  if (typeof navigator === 'undefined') return DEFAULT_LOCALE
  try {
    const browserLocale = navigator.language || 'en-NG'
    const requestedLanguage = browserLocale.split('-')[0].toLowerCase()
    const language = LANGUAGES.some((item) => item.code === requestedLanguage) ? requestedLanguage : 'en'
    const regionalLocale = browserLocale.toLowerCase().startsWith(language + '-')
      ? browserLocale
      : REGIONAL_LOCALES.find((item) => item.language === language)?.locale ?? language
    const timezone = Intl.DateTimeFormat().resolvedOptions().timeZone || DEFAULT_LOCALE.timezone
    return { ...DEFAULT_LOCALE, language, regional_locale: regionalLocale, timezone }
  } catch {
    return DEFAULT_LOCALE
  }
}

// Translation strings scaffold
type TranslationKeys = {
  // Common
  dashboard: string
  crm: string
  finance: string
  tasks: string
  projects: string
  chat: string
  people: string
  settings: string
  logout: string
  save: string
  cancel: string
  delete: string
  edit: string
  search: string
  // Dashboard
  welcome: string
  todayOverview: string
  // CRM
  deals: string
  contacts: string
  pipeline: string
  hotDeal: string
  // Finance
  invoices: string
  payments: string
  // Tasks
  myTasks: string
  completed: string
  pending: string
  // Pricing
  pricingEyebrow: string
  pricingHeadline: string
  pricingSubheadline: string
  monthly: string
  yearly: string
  save2months: string
  startFree: string
  ctaQuote: string
  ctaSubtext: string
  footerTagline: string
  home: string
  reach: string
  money: string
  operations: string
  organization: string
  calendar: string
  inventory: string
  reports: string
  support: string
  notifications: string
  branding: string
  searchJump: string
  quickCapture: string
  more: string
  upgradeToPro: string
  signOut: string
  timezone: string
  timezoneDescription: string
  workspaceTimezone: string
  timezoneHint: string
}

export const TRANSLATION_KEYS: readonly (keyof TranslationKeys)[] = [
  'dashboard','crm','finance','tasks','projects','chat','people','settings','logout','save','cancel','delete','edit','search',
  'welcome','todayOverview','deals','contacts','pipeline','hotDeal','invoices','payments','myTasks','completed','pending',
  'pricingEyebrow','pricingHeadline','pricingSubheadline','monthly','yearly','save2months','startFree','ctaQuote','ctaSubtext','footerTagline',
  'home',
  'reach',
  'money',
  'operations',
  'organization',
  'calendar',
  'inventory',
  'reports',
  'support',
  'notifications',
  'branding',
  'searchJump',
  'quickCapture',
  'more',
  'upgradeToPro',
  'signOut',
  'timezone',
  'timezoneDescription',
  'workspaceTimezone',
  'timezoneHint',
]

const translations: Record<string, Partial<TranslationKeys>> = {
  en: {
    dashboard: 'Dashboard',
    crm: 'CRM',
    finance: 'Finance',
    tasks: 'Tasks',
    projects: 'Projects',
    chat: 'Chat',
    people: 'People',
    settings: 'Settings',
    logout: 'Logout',
    save: 'Save',
    cancel: 'Cancel',
    delete: 'Delete',
    edit: 'Edit',
    search: 'Search',
    welcome: 'Welcome back',
    todayOverview: "Today's Overview",
    deals: 'Deals',
    contacts: 'Contacts',
    pipeline: 'Pipeline',
    hotDeal: 'Hot Deal',
    invoices: 'Invoices',
    payments: 'Payments',
    myTasks: 'My Tasks',
    completed: 'Completed',
    pending: 'Pending',
    // Pricing
    pricingEyebrow: 'Pricing — Job Ticket AV-2026',
    pricingHeadline: 'Stop running your business from memory.',
    pricingSubheadline: 'One system for your jobs, your inventory, and your money — priced the way your business already thinks: per seat, per month, no IT department required.',
    monthly: 'Monthly',
    yearly: 'Yearly',
    save2months: 'Save 2 months',
    startFree: 'Start free setup',
    ctaQuote: 'Your crews are on sites you can\'t visit daily. Your factory runs out of resin without warning. Find out before it\'s an emergency.',
    ctaSubtext: 'Setup: 30 minutes · Works on low-end Android · Naira, VAT & WHT built in',
    footerTagline: 'The Business Operating System — Lagos, Nigeria',
    home: "Home",
    reach: "Reach",
    money: "Money",
    operations: "Operations",
    organization: "Organization",
    calendar: "Calendar",
    inventory: "Inventory",
    reports: "Reports",
    support: "Support",
    notifications: "Notifications",
    branding: "Branding",
    searchJump: "Search or jump to…",
    quickCapture: "Quick Capture",
    more: "More",
    upgradeToPro: "Upgrade to Pro",
    signOut: "Sign out",
    timezone: "Time zone",
    timezoneDescription: "Dates and times across your workspace use this IANA time zone.",
    workspaceTimezone: "Workspace time zone",
    timezoneHint: "New workspaces start with your browser time zone. You can change it independently of your language and business currency.",
  },
  yo: {
    dashboard: 'Ẹ̀bù ilé',
    crm: 'CRM',
    finance: 'Owo',
    tasks: 'Iṣẹ́',
    projects: 'Àwọn iṣẹ́',
    chat: 'Ọ̀rọ̀',
    people: 'Àwọn ènìyàn',
    settings: 'Ètò',
    logout: 'Jáde',
    save: 'Fọ̀kọ̀',
    cancel: 'Kọ̀',
    delete: 'Pa',
    edit: 'Ṣàtúnṣe',
    search: 'Wa',
    welcome: 'Káàbọ̀ padà',
    todayOverview: 'Àkọ́sílẹ̀ òní',
    deals: 'Àwọn ipèsi',
    contacts: 'Àwọn ẹ̀bí',
    pipeline: 'Ibiti',
    hotDeal: 'Ipèsi búburú',
    invoices: 'Awọn iwe-owo',
    payments: 'Awọn sisanwo',
    myTasks: 'Awọn iṣẹ́ mi',
    completed: 'Ti parí',
    pending: 'Ti fojú',
    // Pricing
    pricingEyebrow: 'Iwé Owo — AV-2026',
    pricingHeadline: 'Ma ṣe tẹ̀siwaju lọ́pọ̀ láti ṣe iṣẹ́ rẹ.',
    pricingSubheadline: 'Ẹ̀yà kan fún iṣẹ́ rẹ, ipamọ́ra rẹ, àti owó rẹ — owo ti wà ninu àlàáfíà.',
    monthly: 'Oṣù kọ̀ọ̀kan',
    yearly: 'Ọdún kọ̀ọ̀kan',
    save2months: 'Fipamọ́ ọdún méjì',
    startFree: 'Bẹ̀rẹ̀ setup libre',
    ctaQuote: 'Ọ̀dọ́ rẹ wà lálú ounjẹ́ lásìkò. Rí i síwájú kí ó jẹ́ ìdádúró.',
    ctaSubtext: 'Setup: àkókò 30 mins · Nṣiṣẹ́ lórí Android alámu · Naira, VAT & WHT wà nínú',
    footerTagline: 'Ọ̀pọ̀ Iṣẹ́ Ìdaraya — Lagos, Nigeria',
    home: "Ilé",
    reach: "Ìbáṣepọ̀",
    money: "Owó",
    operations: "Ìṣiṣẹ́",
    organization: "Ètò Àjọ",
    calendar: "Kàlẹ́ńdà",
    inventory: "Àkójọpọ̀",
    reports: "Àwọn ìròyìn",
    support: "Ìrànwọ́",
    notifications: "Àwọn ìfitónilétí",
    branding: "Àmì ọjà",
    searchJump: "Wá tàbí lọ sí…",
    quickCapture: "Àkọsílẹ̀ kíákíá",
    more: "Síi",
    upgradeToPro: "Gbélárugẹ sí Pro",
    signOut: "Jáde",
    timezone: "Agbègbè àkókò",
    timezoneDescription: "Àwọn ọjọ́ àti àkókò inú ààyè iṣẹ́ rẹ lo agbègbè àkókò IANA yìí.",
    workspaceTimezone: "Agbègbè àkókò ààyè iṣẹ́",
    timezoneHint: "Àwọn ààyè iṣẹ́ tuntun bẹ̀rẹ̀ pẹ̀lú agbègbè àkókò aṣàwákiri rẹ. O lè yí i padà lọ́tọ̀ sí èdè àti owó iṣẹ́ rẹ.",
  },
  ha: {
    dashboard: 'Dashboard',
    crm: 'CRM',
    finance: 'Kuɗi',
    tasks: 'Aikayi',
    projects: 'Ayyukan',
    chat: 'Zagi',
    people: 'Mutane',
    settings: 'Saituna',
    logout: 'Fita',
    save: 'Ajiye',
    cancel: 'Soke',
    delete: 'Goge',
    edit: 'Shirya',
    search: 'Nema',
    welcome: 'Barka da komawa',
    todayOverview: 'Bayani na yau',
    deals: 'Yard',
    contacts: 'Masu tuntuɓi',
    pipeline: 'Gudanarwa',
    hotDeal: 'Hulda mai zafi',
    invoices: 'Takardu',
    payments: 'Biyan kuɗi',
    myTasks: 'Ayyukana',
    completed: 'Anayi cikakke',
    pending: 'Aka jiran',
    // Pricing
    pricingEyebrow: 'Kashe Kuɗi — AV-2026',
    pricingHeadline: 'Ka daina gudanar da kasuwanci da zuciya ka kaɗai.',
    pricingSubheadline: 'Tsarin guda don ayyukan ka, ajiya, da kuɗin ka — farashin da ake tunani.',
    monthly: 'Na wata',
    yearly: 'Na shekara',
    save2months: 'Ajiye watanni 2',
    startFree: 'Fara kyauta',
    ctaQuote: 'Yan uwanku suna wuri da ba za a iya ziyartar su ba. Ka gani kafin ya zama matsala.',
    ctaSubtext: 'Saiti: minti 30 · Yana aiki akan Android · Naira, VAT & WHT an haɗa su',
    footerTagline: 'Tsarin Kasuwanci — Lagos, Nigeria',
    home: "Gida",
    reach: "Sadarwa",
    money: "Kuɗi",
    operations: "Ayyuka",
    organization: "Ƙungiya",
    calendar: "Kalanda",
    inventory: "Hajjo",
    reports: "Rahotanni",
    support: "Taimako",
    notifications: "Sanarwa",
    branding: "Alamar kasuwanci",
    searchJump: "Nema ko je zuwa…",
    quickCapture: "Kama da sauri",
    more: "Ƙari",
    upgradeToPro: "Haɓaka zuwa Pro",
    signOut: "Fita",
    timezone: "Yankin lokaci",
    timezoneDescription: "Kwanaki da lokuta a wurin aikinku suna amfani da wannan yankin lokacin IANA.",
    workspaceTimezone: "Yankin lokacin wurin aiki",
    timezoneHint: "Sabbin wuraren aiki suna farawa da yankin lokacin burauzarku. Kuna iya canza shi ba tare da canza harshe ko kuɗin kasuwancinku ba.",
  },
  ig: {
    dashboard: 'Ncheta',
    crm: 'CRM',
    finance: 'Mmanụ̀',
    tasks: 'Nke a zụrụ',
    projects: 'Meba',
    chat: 'Okwu',
    people: 'Ndị mmadụ',
    settings: 'Nhazi',
    logout: 'Pụọ',
    save: 'Chee',
    cancel: 'Kagbuo',
    delete: 'Mechie',
    edit: 'Dezie',
    search: 'Chọọ',
    welcome: 'Nwere anya',
    todayOverview: 'Ncheta taa',
    deals: 'Ndewere',
    contacts: 'Ndị na-akpakọrọ',
    pipeline: 'Akụkọ',
    hotDeal: 'Ndewere kpaliri',
    invoices: 'Akụkọ ego',
    payments: 'Mmanụ ego',
    myTasks: 'M ga eme',
    completed: 'Emechara',
    pending: 'Na-echere',
    // Pricing
    pricingEyebrow: 'Nhazi Ọnya — AV-2026',
    pricingHeadline: 'Kwụsị ịme azụmaahịa gị site na ncheta.',
    pricingSubheadline: 'Usoro otu maka ọrụ gị, nchekwa, na ego gị — ọnụ ahịa dị ka ị chere ya.',
    monthly: 'Kwa ọnwa',
    yearly: 'Kwa afọ',
    save2months: 'Chekwaa ọnwa 2',
    startFree: 'Bido nwere obi ụtọ',
    ctaQuote: 'Ndị otu gị dị na ebe ịnwere ike ịnwale kwa ụbọchị. Chọpụta ya tupu ọ bụrụ nsogbu.',
    ctaSubtext: 'Nhazi: nkeji 30 · Na-arụ ọrụ na Android · Naira, VAT & WHT edobere',
    footerTagline: 'Usoro Azụmaahịa — Lagos, Nigeria',
    home: "Ụlọ",
    reach: "Mmekọrịta",
    money: "Ego",
    operations: "Ọrụ",
    organization: "Nhazi ụlọ ọrụ",
    calendar: "Kalenda",
    inventory: "Ngwa ahịa",
    reports: "Akụkọ",
    support: "Enyemaka",
    notifications: "Ọkwa",
    branding: "Akara azụmahịa",
    searchJump: "Chọọ ma ọ bụ gaa…",
    quickCapture: "Ndekọ ọsọ",
    more: "Ọzọ",
    upgradeToPro: "Bulite na Pro",
    signOut: "Pụọ",
    timezone: "Mpaghara oge",
    timezoneDescription: "Ụbọchị na oge dị na ebe ọrụ gị na-eji mpaghara oge IANA a.",
    workspaceTimezone: "Mpaghara oge ebe ọrụ",
    timezoneHint: "Ebe ọrụ ọhụrụ na-amalite na mpaghara oge ihe nchọgharị gị. Ị nwere ike ịgbanwe ya iche na asụsụ na ego azụmahịa gị.",
  },
  fr: {
    dashboard: 'Tableau de bord',
    crm: 'CRM',
    finance: 'Finance',
    tasks: 'Tâches',
    projects: 'Projets',
    chat: 'Discussion',
    people: 'Personnes',
    settings: 'Paramètres',
    logout: 'Déconnexion',
    save: 'Enregistrer',
    cancel: 'Annuler',
    delete: 'Supprimer',
    edit: 'Modifier',
    search: 'Rechercher',
    welcome: 'Bon retour',
    todayOverview: "Aperçu d'aujourd'hui",
    deals: 'Offres',
    contacts: 'Contacts',
    pipeline: 'Pipeline',
    hotDeal: 'Affaire chaude',
    invoices: 'Factures',
    payments: 'Paiements',
    myTasks: 'Mes tâches',
    completed: 'Terminées',
    pending: 'En attente',
    // Pricing
    pricingEyebrow: 'Tarification — AV-2026',
    pricingHeadline: 'Arrêtez de gérer votre entreprise de mémoire.',
    pricingSubheadline: 'Un système pour vos emplois, votre inventaire et votre argent.',
    monthly: 'Mensuel',
    yearly: 'Annuel',
    save2months: 'Économisez 2 mois',
    startFree: 'Commencer gratuitement',
    ctaQuote: 'Vos équipes sont sur des sites que vous ne pouvez pas visiter chaque jour.',
    ctaSubtext: 'Configuration: 30 minutes · Fonctionne sur Android · Naira, TVA et WHT intégrés',
    footerTagline: 'Le Système d\'Exploitation Métier — Lagos, Nigeria',
    home: "Accueil",
    reach: "Relations",
    money: "Finances",
    operations: "Opérations",
    organization: "Organisation",
    calendar: "Calendrier",
    inventory: "Inventaire",
    reports: "Rapports",
    support: "Assistance",
    notifications: "Notifications",
    branding: "Image de marque",
    searchJump: "Rechercher ou accéder à…",
    quickCapture: "Capture rapide",
    more: "Plus",
    upgradeToPro: "Passer à Pro",
    signOut: "Se déconnecter",
    timezone: "Fuseau horaire",
    timezoneDescription: "Les dates et heures de votre espace de travail utilisent ce fuseau horaire IANA.",
    workspaceTimezone: "Fuseau horaire de l’espace de travail",
    timezoneHint: "Les nouveaux espaces de travail utilisent le fuseau horaire de votre navigateur. Vous pouvez le modifier indépendamment de la langue et de la devise de votre entreprise.",
  },
  es: {
    dashboard: 'Panel',
    crm: 'CRM',
    finance: 'Finanzas',
    tasks: 'Tareas',
    projects: 'Proyectos',
    chat: 'Chat',
    people: 'Personas',
    settings: 'Configuración',
    logout: 'Cerrar sesión',
    save: 'Guardar',
    cancel: 'Cancelar',
    delete: 'Eliminar',
    edit: 'Editar',
    search: 'Buscar',
    welcome: 'Bienvenido',
    todayOverview: 'Resumen de hoy',
    deals: 'Negocios',
    contacts: 'Contactos',
    pipeline: 'Embudo',
    hotDeal: 'Negocio urgente',
    invoices: 'Facturas',
    payments: 'Pagos',
    myTasks: 'Mis tareas',
    completed: 'Completadas',
    pending: 'Pendientes',
    // Pricing
    pricingEyebrow: 'Precios — AV-2026',
    pricingHeadline: 'Deja de gestionar tu negocio desde la memoria.',
    pricingSubheadline: 'Un sistema para tus trabajos, inventario y dinero.',
    monthly: 'Mensual',
    yearly: 'Anual',
    save2months: 'Ahorra 2 meses',
    startFree: 'Empezar gratis',
    ctaQuote: 'Tus equipos están en sitios que no puedes visitar todos los días.',
    ctaSubtext: 'Configuración: 30 minutos · Funciona en Android · Naira, IVA y WHT integrados',
    footerTagline: 'El Sistema Operativo de Negocios — Lagos, Nigeria',
    home: "Inicio",
    reach: "Relaciones",
    money: "Finanzas",
    operations: "Operaciones",
    organization: "Organización",
    calendar: "Calendario",
    inventory: "Inventario",
    reports: "Informes",
    support: "Soporte",
    notifications: "Notificaciones",
    branding: "Marca",
    searchJump: "Buscar o ir a…",
    quickCapture: "Captura rápida",
    more: "Más",
    upgradeToPro: "Actualizar a Pro",
    signOut: "Cerrar sesión",
    timezone: "Zona horaria",
    timezoneDescription: "Las fechas y horas de tu espacio de trabajo usan esta zona horaria IANA.",
    workspaceTimezone: "Zona horaria del espacio de trabajo",
    timezoneHint: "Los nuevos espacios de trabajo comienzan con la zona horaria de tu navegador. Puedes cambiarla independientemente del idioma y la moneda de tu empresa.",
  },
  ar: {
    dashboard: 'لوحة القيادة',
    crm: 'إدارة العملاء',
    finance: 'المالية',
    tasks: 'المهام',
    projects: 'المشاريع',
    // Pricing
    pricingEyebrow: 'التسعير — AV-2026',
    pricingHeadline: 'توقف عن إدارة عملك من الذاكرة.',
    pricingSubheadline: 'نظام واحد لعملك ومخزونك وأموالك.',
    monthly: 'شهري',
    yearly: 'سنوي',
    save2months: 'وفر شهرين',
    startFree: 'ابدأ مجاناً',
    ctaQuote: 'فريقك في مواقع لا يمكنك زيارتها يومياً.',
    ctaSubtext: 'الإعداد: 30 دقيقة · يعمل على أندرويد · النيرا والضريبة included',
    footerTagline: 'نظام تشغيل الأعمال — لاغوس، نيجيريا',
    chat: 'الدردشة',
    people: 'الأشخاص',
    settings: 'الإعدادات',
    logout: 'تسجيل الخروج',
    save: 'حفظ',
    cancel: 'إلغاء',
    delete: 'حذف',
    edit: 'تعديل',
    search: 'بحث',
    welcome: 'مرحبًا بعودتك',
    todayOverview: 'نظرة عامة اليوم',
    deals: 'صفقات',
    contacts: 'جهات الاتصال',
    pipeline: 'المحفل',
    hotDeal: 'صفقة ساخنة',
    invoices: 'الفواتير',
    payments: 'المدفوعات',
    myTasks: 'مهامي',
    completed: 'مكتمل',
    pending: 'قيد الانتظار',
    home: "الرئيسية",
    reach: "التواصل",
    money: "المال",
    operations: "العمليات",
    organization: "المؤسسة",
    calendar: "التقويم",
    inventory: "المخزون",
    reports: "التقارير",
    support: "الدعم",
    notifications: "الإشعارات",
    branding: "الهوية",
    searchJump: "بحث أو الانتقال إلى…",
    quickCapture: "التقاط سريع",
    more: "المزيد",
    upgradeToPro: "الترقية إلى Pro",
    signOut: "تسجيل الخروج",
    timezone: "المنطقة الزمنية",
    timezoneDescription: "تستخدم التواريخ والأوقات في مساحة العمل هذه المنطقة الزمنية من IANA.",
    workspaceTimezone: "المنطقة الزمنية لمساحة العمل",
    timezoneHint: "تبدأ مساحات العمل الجديدة بالمنطقة الزمنية لمتصفحك. يمكنك تغييرها بشكل مستقل عن اللغة وعملة النشاط التجاري.",
  },
  pt: {
    dashboard: 'Painel',
    crm: 'CRM',
    finance: 'Finanças',
    tasks: 'Tarefas',
    projects: 'Projetos',
    chat: 'Chat',
    people: 'Pessoas',
    settings: 'Configurações',
    logout: 'Sair',
    save: 'Salvar',
    cancel: 'Cancelar',
    delete: 'Excluir',
    edit: 'Editar',
    search: 'Pesquisar',
    welcome: 'Bem-vindo de volta',
    todayOverview: 'Visão geral de hoje',
    deals: 'Negócios',
    contacts: 'Contatos',
    // Pricing
    pricingEyebrow: 'Preços — AV-2026',
    pricingHeadline: 'Pare de gerenciar seu negócio pela memória.',
    pricingSubheadline: 'Um sistema para seus trabalhos, inventário e dinheiro.',
    monthly: 'Mensal',
    yearly: 'Anual',
    save2months: 'Economize 2 meses',
    startFree: 'Começar grátis',
    ctaQuote: 'Sua equipe está em locais que você não pode visitar todos os dias.',
    ctaSubtext: 'Configuração: 30 minutos · Funciona no Android · Naira, IVA e WHT incluídos',
    footerTagline: 'O Sistema Operacional de Negócios — Lagos, Nigéria',
    pipeline: 'Funil',
    hotDeal: 'Negócio quente',
    invoices: 'Faturas',
    payments: 'Pagamentos',
    myTasks: 'Minhas tarefas',
    completed: 'Concluídas',
    pending: 'Pendentes',
    home: "Início",
    reach: "Relacionamento",
    money: "Finanças",
    operations: "Operações",
    organization: "Organização",
    calendar: "Calendário",
    inventory: "Inventário",
    reports: "Relatórios",
    support: "Suporte",
    notifications: "Notificações",
    branding: "Marca",
    searchJump: "Pesquisar ou ir para…",
    quickCapture: "Captura rápida",
    more: "Mais",
    upgradeToPro: "Atualizar para Pro",
    signOut: "Sair",
    timezone: "Fuso horário",
    timezoneDescription: "As datas e horas do espaço de trabalho usam este fuso horário IANA.",
    workspaceTimezone: "Fuso horário do espaço de trabalho",
    timezoneHint: "Novos espaços de trabalho começam com o fuso horário do seu navegador. Pode alterá-lo independentemente do idioma e da moeda da empresa.",
  },
  zh: {
    dashboard: '仪表板',
    crm: '客户管理',
    finance: '财务',
    tasks: '任务',
    projects: '项目',
    chat: '聊天',
    people: '人员',
    settings: '设置',
    logout: '退出',
    save: '保存',
    cancel: '取消',
    delete: '删除',
    edit: '编辑',
    search: '搜索',
    welcome: '欢迎回来',
    todayOverview: '今日概览',
    deals: '交易',
    contacts: '联系人',
    pipeline: '管道',
    hotDeal: '热门交易',
    invoices: '发票',
    payments: '付款',
    myTasks: '我的任务',
    completed: '已完成',
    pending: '待处理',
    // Pricing
    pricingEyebrow: '定价 — AV-2026',
    pricingHeadline: '不要再凭记忆经营您的业务。',
    pricingSubheadline: '一个系统管理您的工作、库存和资金。',
    monthly: '每月',
    yearly: '每年',
    save2months: '节省2个月',
    startFree: '免费开始',
    ctaQuote: '您的团队在您无法每天访问的现场工作。',
    ctaSubtext: '设置: 30分钟 · 适用于Android · 奈拉、增值税和预扣税已包含',
    footerTagline: '商业操作系统 — 尼日利亚拉各斯',
    home: "首页",
    reach: "客户与联系",
    money: "财务",
    operations: "运营",
    organization: "组织",
    calendar: "日历",
    inventory: "库存",
    reports: "报告",
    support: "支持",
    notifications: "通知",
    branding: "品牌",
    searchJump: "搜索或跳转到…",
    quickCapture: "快速记录",
    more: "更多",
    upgradeToPro: "升级到 Pro",
    signOut: "退出",
    timezone: "时区",
    timezoneDescription: "工作区中的日期和时间使用此 IANA 时区。",
    workspaceTimezone: "工作区时区",
    timezoneHint: "新工作区默认使用浏览器时区。你可以独立于语言和业务货币更改它。",
  },
  hi: {
    dashboard: 'डैशबोर्ड',
    crm: 'सीआरएम',
    finance: 'वित्त',
    tasks: 'कार्य',
    projects: 'परियोजनाएं',
    chat: 'चैट',
    people: 'लोग',
    settings: 'सेटिंग्स',
    logout: 'लॉग आउट',
    save: 'सहेजें',
    cancel: 'रद्द करें',
    delete: 'हटाएं',
    edit: 'संपादित करें',
    search: 'खोजें',
    welcome: 'वापसी पर स्वागत है',
    todayOverview: 'आज का अवलोकन',
    deals: 'सौदे',
    contacts: 'संपर्क',
    pipeline: 'पाइपलाइन',
    hotDeal: 'गर्म सौदा',
    invoices: 'चालान',
    payments: 'भुगतान',
    myTasks: 'मेरे कार्य',
    completed: 'पूर्ण',
    pending: 'लंबित',
    // Pricing
    pricingEyebrow: 'मूल्य निर्धारण — AV-2026',
    pricingHeadline: 'याददाश्त से अपना व्यापार चलाना बंद करें।',
    pricingSubheadline: 'अपने काम, इन्वेंट्री और पैसे के लिए एक ही सिस्टम।',
    monthly: 'मासिक',
    yearly: 'वार्षिक',
    save2months: '2 महीने बचाएं',
    startFree: 'मुफ्त शुरू करें',
    ctaQuote: 'आपकी टीम उन जगहों पर है जहाँ आप रोज़ नहीं जा सकते।',
    ctaSubtext: 'सेटअप: 30 मिनट · Android पर काम करता है · नायरा, वैट और डब्ल्यूएचटी शामिल',
    footerTagline: 'बिज़नेस ऑपरेटिंग सिस्टम — लागोस, नाइजीरिया',
    home: "होम",
    reach: "संपर्क",
    money: "वित्त",
    operations: "संचालन",
    organization: "संगठन",
    calendar: "कैलेंडर",
    inventory: "इन्वेंटरी",
    reports: "रिपोर्ट",
    support: "सहायता",
    notifications: "सूचनाएं",
    branding: "ब्रांडिंग",
    searchJump: "खोजें या जाएं…",
    quickCapture: "त्वरित कैप्चर",
    more: "अधिक",
    upgradeToPro: "Pro में अपग्रेड करें",
    signOut: "लॉग आउट",
    timezone: "समय क्षेत्र",
    timezoneDescription: "आपके कार्यक्षेत्र की तारीखें और समय इस IANA समय क्षेत्र का उपयोग करते हैं।",
    workspaceTimezone: "कार्यस्थल का समय क्षेत्र",
    timezoneHint: "नए कार्यक्षेत्र आपके ब्राउज़र के समय क्षेत्र से शुरू होते हैं। आप इसे भाषा और व्यवसाय की मुद्रा से अलग बदल सकते हैं.",
  },
}

type LocaleContextType = {
  locale: Locale
  loading: boolean
  currency: string
  setCurrency: (code: string) => void
  setLanguage: (code: string) => void
  setTimezone: (timezone: string) => void
  t: (key: keyof TranslationKeys, fallback?: string) => string
  translations: Partial<TranslationKeys>
}

const LocaleContext = createContext<LocaleContextType | undefined>(undefined)

export function LocaleProvider({ children }: { children: ReactNode }) {
  const [currency, setCurrencyState] = useState(() => {
    let selected = 'NGN'
    if (typeof window !== 'undefined') {
      try {
        const stored = (window.localStorage.getItem(CURRENCY_STORAGE_KEY) || 'NGN').toUpperCase()
        selected = CURRENCY_CATALOG.some((option) => option.code === stored) ? stored : 'NGN'
      } catch {
        selected = 'NGN'
      }
    }
    setActiveCurrency(selected)
    return selected
  })

  const [locale, setLocale] = useState<Locale>(() => {
    let initial = DEFAULT_LOCALE
    if (typeof window === 'undefined') {
      setActiveLocale(initial.regional_locale)
      setActiveTimeZone(initial.timezone)
      return initial
    }
    try {
      const stored = window.localStorage.getItem(LOCALE_STORAGE_KEY)
      const browserDefaults = getBrowserDefaultLocale()
      if (!stored) initial = browserDefaults
      else {
        const parsed = JSON.parse(stored) as Partial<Locale>
        const code = typeof parsed.language === 'string' ? parsed.language : browserDefaults.language
        if (!LANGUAGES.some((item) => item.code === code)) initial = browserDefaults
        else {
          const regional = typeof parsed.regional_locale === 'string' && parsed.regional_locale.startsWith(code + '-')
            ? parsed.regional_locale
            : REGIONAL_LOCALES.find((item) => item.language === code)?.locale ?? code
          const requestedTimeZone = typeof parsed.timezone === 'string' ? parsed.timezone : browserDefaults.timezone
          let timezone = browserDefaults.timezone
          try {
            timezone = new Intl.DateTimeFormat('en', { timeZone: requestedTimeZone }).resolvedOptions().timeZone
          } catch {
            // Ignore invalid persisted IANA identifiers and fall back to the browser zone.
          }
          initial = { ...DEFAULT_LOCALE, ...parsed, language: code, regional_locale: regional, timezone }
        }
      }
    } catch {
      initial = getBrowserDefaultLocale()
    }
    setActiveLocale(initial.regional_locale || initial.language)
    setActiveTimeZone(initial.timezone)
    return initial
  })
  const [loading] = useState(false)

  const language = LANGUAGES.find((l) => l.code === locale.language) || LANGUAGES[0]

  useEffect(() => {
    document.documentElement.dir = language.dir
    document.documentElement.lang = locale.regional_locale || language.code
    setActiveLocale(locale.regional_locale || language.code)
    setActiveCurrency(currency)
    setActiveTimeZone(locale.timezone)
  }, [language, locale.regional_locale, locale.timezone, currency])

  const setTimezone = useCallback((timezone: string) => {
    try {
      const normalized = new Intl.DateTimeFormat('en', { timeZone: timezone }).resolvedOptions().timeZone
      setLocale((current) => ({ ...current, timezone: normalized }))
    } catch {
      // Ignore unsupported time-zone identifiers and keep the last valid selection.
    }
  }, [])

  const setCurrency = useCallback((code: string) => {
    const normalized = code.trim().toUpperCase()
    if (CURRENCY_CATALOG.some((option) => option.code === normalized)) setCurrencyState(normalized)
  }, [])

  const setLanguage = useCallback((code: string) => {
    if (!LANGUAGES.some((item) => item.code === code)) return
    const regional = REGIONAL_LOCALES.find((item) => item.language === code)?.locale ?? code
    setLocale(prev => ({ ...prev, language: code, regional_locale: regional }))
  }, [])

  useEffect(() => {
    try {
      window.localStorage.setItem(LOCALE_STORAGE_KEY, JSON.stringify(locale))
    } catch {
      // Storage can be unavailable in private/restricted browser contexts.
    }
  }, [locale])

  useEffect(() => { try { window.localStorage.setItem(CURRENCY_STORAGE_KEY, currency) } catch { /* best effort */ } }, [currency])

  const t = useCallback((key: keyof TranslationKeys, fallback?: string): string => {
    const langTranslations = translations[locale.language]
    if (langTranslations && langTranslations[key]) {
      return langTranslations[key]!
    }
    // Fallback to English
    if (translations.en[key]) {
      return translations.en[key]!
    }
    return fallback || key
  }, [locale.language])

  const currentTranslations = translations[locale.language] || translations.en

  return (
    <LocaleContext.Provider value={{ locale, loading, currency, setCurrency, setLanguage, setTimezone, t, translations: currentTranslations }}>
      {children}
    </LocaleContext.Provider>
  )
}

export function useLocale() {
  const context = useContext(LocaleContext)
  if (!context) throw new Error('useLocale must be used within LocaleProvider')
  return context
}

// Alias for compatibility with i18n.tsx conventions
export function useTranslation() {
  return useLocale()
}

export function getTranslationCoverage(languageCode: string) {
  const catalog = translations[languageCode] || {}
  const translated = TRANSLATION_KEYS.filter((key) => typeof catalog[key] === 'string' && catalog[key]!.trim().length > 0)
  return { languageCode, total: TRANSLATION_KEYS.length, translated: translated.length, missing: TRANSLATION_KEYS.filter((key) => !translated.includes(key)) }
}

export function getLiveTranslationCoverage() {
  return LIVE_LANGUAGE_CODES.map(getTranslationCoverage)
}
