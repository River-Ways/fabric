import { useLocation } from 'react-router-dom'
import { LegalPage, LegalSection, LegalTable } from '../components/LegalPage'
import { LEGAL_CONTENT, type LegalBlock } from '../lib/legalContent'
import NotFound from './NotFound'

function Block({ block }: { block: LegalBlock }) {
  if (block.kind === 'p') {
    return <p>{block.text}</p>
  }
  if (block.kind === 'ul') {
    return (
      <ul className="list-disc pl-5 space-y-2">
        {block.items.map((item, i) => (
          <li key={i}>{item}</li>
        ))}
      </ul>
    )
  }
  return <LegalTable columns={block.columns} rows={block.rows} caption={block.caption} />
}

/**
 * Renders any /legal/* document from its declared content.
 *
 * One component for every document: the version header, the counsel notice and
 * the section styling live in `LegalPage`, so they cannot diverge between
 * pages. Adding a document is a content change, not a new page component.
 */
export default function LegalDocumentPage() {
  const { pathname } = useLocation()
  const content = LEGAL_CONTENT[pathname]

  if (!content) return <NotFound />

  return (
    <LegalPage path={pathname}>
      {content.sections.map(section => (
        <LegalSection key={section.title} title={section.title}>
          {section.blocks.map((block, i) => (
            <Block key={i} block={block} />
          ))}
        </LegalSection>
      ))}
    </LegalPage>
  )
}
