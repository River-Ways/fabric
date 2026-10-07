export const AVENIZE_OBJECT_FIELD_TYPES = ['text','long_text','number','currency','date','datetime','boolean','select','multi_select','email','phone','url','relation'] as const;
export type AvenizeObjectFieldType = typeof AVENIZE_OBJECT_FIELD_TYPES[number];
export type AvenizeObjectOpenRecordIn = 'side_panel' | 'record_page';
export type AvenizeObjectViewType = 'table' | 'kanban' | 'calendar' | 'list';
export interface AvenizeObjectDefinition { key:string; label:string; pluralLabel:string; sourceTable:string; icon?:string; description?:string; openRecordIn?:AvenizeObjectOpenRecordIn; fields?:AvenizeObjectFieldDefinition[]; }
export interface AvenizeObjectFieldDefinition { key:string; label:string; type:AvenizeObjectFieldType; required?:boolean; visible?:boolean; filterable?:boolean; sortable?:boolean; options?:Array<{value:string;label:string}>; validation?:Record<string,unknown>; }
export interface AvenizeObjectViewDefinition { name:string; type:AvenizeObjectViewType; columns:string[]; filters?:Array<Record<string,unknown>>; sorts?:Array<{field:string;direction:'asc'|'desc'}>; groupBy?:string; }
