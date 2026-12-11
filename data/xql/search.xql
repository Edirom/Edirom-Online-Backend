xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Performs a full-text search in an edition and returns the results as an HTML fragment.
 :
 : Searches TEI texts and titles, MEI documents and titles, editorial comments (by text or
 : xml:id) and HTML documents (with or without XHTML namespace). Hits are ranked by score.
 : Each result shows the localized title and a keyword-in-context summary; only the first
 : three matches per document are visible, the rest can be expanded.
 :
 : Request parameters:
 :   - edition: URI of the edition
 :   - term: the search term
 :
 : @return an HTML div with the class "searchResult"
 :)

(: IMPORTS ================================================================= :)

import module namespace kwic = "http://exist-db.org/xquery/kwic";
import module namespace transform="http://exist-db.org/xquery/transform";

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";
import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace html = "http://www.w3.org/1999/xhtml";
declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace tei = "http://www.tei-c.org/ns/1.0";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "xhtml";
declare option output:media-type "text/html";

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Callback function for `kwic:get-summary`
 : Contrary to the documentation at https://exist-db.org/exist/apps/doc/kwic (1Q18)
 : this function has to return a node(), see https://github.com/eXist-db/exist/issues/4239
 :
 : @param $node The text node of the context
 : @param $mode "before" for context preceding the match, otherwise context following it
 : @return A text node with the content padded by a space on the side facing the match
 :)
declare function local:filter($node as node(), $mode as xs:string) as node()? {
    if ($mode eq 'before') then
        text { concat($node, ' ') }
    else
        text { concat(' ', $node) }
};

(:~
 : Builds a positional path to a node, e.g. "/TEI[1]/text[1]/body[1]/p[3]".
 : Positions count preceding siblings with the same local name.
 :
 : @param $node The node to describe
 : @return The path as xs:string
 :)
declare function local:getPath($node as node()) as xs:string {
    let $localName := local-name($node)
    let $parentPath :=
        if ($node/..) then
            (local:getPath($node/..))
        else
            ('')
    return
        concat($parentPath, '/', $localName, '[', count($node/preceding-sibling::*[local-name(.) eq $localName]) + 1, ']')
};

(: QUERY BODY ============================================================== :)

let $lang := eutil:getSetLanguage(())
let $edition := request:get-parameter('edition', '')
let $term := request:get-parameter('term', '')

let $trans :=
    <xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" version="2.0">
        <!--<xsl:output encoding="UTF-8" media-type="text/xhmtl" method="xhtml" omit-xml-declaration="yes" indent="yes"/>-->
        <xsl:template
            match="/">
            <xsl:apply-templates/>
        </xsl:template>
        <xsl:template match="a">
            <xsl:variable name="elem" select="."/>
            <span class="hit" onclick="{{$elem/string(@href)}}">
                <xsl:apply-templates/>
            </span>
        </xsl:template>
        <xsl:template match="element() | @*">
            <xsl:copy>
                <xsl:apply-templates select="@* | node()"/>
            </xsl:copy>
        </xsl:template>
    </xsl:stylesheet>

let $return :=
    <div class="searchResult">{
        
        let $search :=
            if (string-length($term) gt 0) then (
                edition:collection($edition)//tei:text[ft:query(., $term)]/ancestor::tei:TEI
                | edition:collection($edition)//tei:title[ft:query(., $term)]/ancestor::tei:TEI
                | edition:collection($edition)//mei:mei[ft:query(., $term)]
                | edition:collection($edition)//mei:title[ft:query(., $term)]/ancestor::mei:mei
                | edition:collection($edition)//mei:annot[ft:query(., $term)][@type eq 'editorialComment']
                | edition:collection($edition)//mei:annot[contains(@xml:id, $term)]
                (: HTML documents — with XHTML namespace :)
                | edition:collection($edition)//html:body[ft:query(., $term)]/ancestor::html:html
                | edition:collection($edition)//html:title[ft:query(., $term)]/ancestor::html:html
                (: HTML documents — without namespace (DOCTYPE html) :)
                | edition:collection($edition)/html[ft:query(.//body, $term)]
                | edition:collection($edition)/html[ft:query(.//title, $term)]
            ) else
                ()
        return (
            
            if (count($search) gt 0) then (
                    (<div class="searchResultOverview">{eutil:getLanguageString('view.window.search.SearchWindow_HitsIn', (), $lang)} <span class="num">{count($search)}</span> {eutil:getLanguageString('view.window.search.SearchWindow_Objects', (), $lang)}:</div>)
            ) else (                
                    (<div class="searchResultOverview">{eutil:getLanguageString('view.window.search.SearchWindow_NoHits', (), $lang)}.</div>)
            ),
            
            for $hit in $search
            let $expanded := kwic:expand($hit)
            let $hitCount := count($expanded//*[./exist:match])
            let $doc := $hit/root()
            let $uri := document-uri($doc)
            let $title := (: Annotation :)
                if (local-name($hit) eq 'annot') then
                    (eutil:getLocalizedTitle($hit, $lang))
                
                (: Work :)
                else if (exists($doc//mei:mei) and exists($doc//mei:work)) then
                    (: MEI3: titleStmt exists inside mei:work :)
                    if (exists($doc//mei:work/mei:titleStmt)) then
                        eutil:getLocalizedTitle($doc//mei:work/mei:titleStmt, $lang)
                    (: MEI4/5: title is a direct child of mei:work :)
                    else if (exists($doc//mei:work/mei:title)) then
                        eutil:getLocalizedTitle($doc//mei:work, $lang)
                    (: fallback: use fileDesc/titleStmt :)
                    else
                        eutil:getLocalizedTitle($doc//mei:meiHead/mei:fileDesc/mei:titleStmt, $lang)
                
                (: Source / Score :)
                else if (exists($doc//mei:mei) and exists($doc//mei:source)) then
                    (: MEI3: titleStmt exists inside mei:source :)
                    if (exists($doc//mei:source/mei:titleStmt)) then
                        eutil:getLocalizedTitle($doc//mei:source/mei:titleStmt, $lang)
                    (: MEI4/5: title is a direct child of mei:source :)
                    else if (exists($doc//mei:source/mei:title)) then
                        eutil:getLocalizedTitle($doc//mei:source, $lang)
                    (: fallback: use fileDesc/titleStmt :)
                    else
                        eutil:getLocalizedTitle($doc//mei:meiHead/mei:fileDesc/mei:titleStmt, $lang)
                
                (: Text :)
                else if (exists($doc/tei:TEI)) then
                    (eutil:getLocalizedTitle($doc//tei:titleStmt, $lang))
                
                (: HTML with XHTML namespace :)
                else if (exists($doc/html:html)) then
                    (string(($doc//html:title)[1]))
                
                (: HTML without namespace :)
                else if (exists($doc/html)) then
                    (string(($doc//title)[1]))
                
                else
                    (string('unknown'))
            
            order by ft:score($hit) descending
            return
                <div class="searchResultDoc">
                    <div class="doc"><span class="resultTitle" onclick="loadLink('xmldb:exist://{$uri}{
                            if (local-name($hit) eq 'annot') then
                                (concat('#', $hit/@xml:id))
                            else
                                ()
                                }?term={replace($term, '"', '\\"')}');">{$title}</span><span
                            class="resultCount">{
                                if ($hitCount gt 1) then
                                    (concat('(', $hitCount, ' ', eutil:getLanguageString('view.window.search.SearchWindow_Hits', (), $lang), ')'))
                                else
                                    (concat('(', $hitCount, ' ', eutil:getLanguageString('view.window.search.SearchWindow_Hit', (), $lang), ')'))
                            }</span></div>
                    {
                        (
                        for $match at $i in $expanded//*[./exist:match]
                        let $path := local:getPath($match)
                        let $internalId :=
                            if (local-name($hit) eq 'annot') then
                                ($hit/@xml:id)
                            else if ($match/@xml:id) then
                                ($match/@xml:id)
                            else
                                ()
                        
                        return
                            <div class="hitP"
                                style="{
                                        if ($i gt 3) then
                                            ('display:none;')
                                        else
                                            ('')
                                    }">{
                                    kwic:get-summary($match, ($match/exist:match)[1], <config width="100" link="loadLink('xmldb:exist://{$uri}{
                                                if ($internalId) then
                                                    (concat('#', $internalId))
                                                else
                                                    ()
                                            }?path={$path}&amp;term={replace($term, '"', '\\"')}');"/>,
                                    local:filter#2
                                    )
                                }</div>
                        ,
                        if ($hitCount gt 3) then
                            (<div class="showMore" onclick="$(this).parent().find('div').show(); $(this).hide();">{
                                eutil:getLanguageString('view.window.search.SearchWindow_ShowAllHits', (), $lang)
                                }</div>)
                        else
                            ()
                        )
                    }</div>
            )
    }
</div>

return
    transform:transform($return, $trans, ())