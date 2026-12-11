xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the help text as an HTML fragment in the current UI language.
 :
 : The language-specific TEI help document is passed through a chain of XSLT transformations:
 : language replacement, TEI body to HTML, removal of head elements, and prefixing of element IDs.
 :
 : Request parameters:
 : - idPrefix: prefix added to all IDs in the resulting HTML, to avoid ID clashes between windows
 :
 : @return The transformed help content as XHTML
 :)

(: IMPORTS ================================================================= :)

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace system = "http://exist-db.org/xquery/system";
declare namespace transform = "http://exist-db.org/xquery/transform";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:media-type "text/html";
declare option output:method "xhtml";
declare option output:indent "yes";
declare option output:omit-xml-declaration "yes";

(: QUERY BODY ============================================================== :)

let $lang := eutil:getSetLanguage(())
let $idPrefix := request:get-parameter('idPrefix', '')

let $base := replace(system:get-module-load-path(), 'embedded-eXist-server', '') (:TODO:)

(: Load the help document for the current language :)
let $uri := concat('xmldb:exist:///db/apps/Edirom-Online-Backend/help/help_', $lang, '.xml')
let $doc := eutil:getDoc($uri)
let $contextPath := request:get-scheme()|| "://" || request:get-server-name() || ":" || request:get-server-port() || request:get-context-path()

(: Step 1: replace language placeholders :)
let $xsl := eutil:getDoc($eutil:xsltBase || '/edirom_langReplacement.xsl')
let $doc := 
    transform:transform($doc, $xsl,
        <parameters>
            <param name="base" value="{concat($eutil:xsltBase, '/')}"/>
            <param name="lang" value="{$lang}"/>
        </parameters>
    )

(: Step 2: convert the TEI body to HTML :)
let $xsl := eutil:getDoc($eutil:xsltBase || '/tei/profiles/edirom-body/teiBody2HTML.xsl')
let $doc :=
    transform:transform($doc, $xsl,
        <parameters>
            <param name="base" value="{concat($eutil:xsltBase, '/')}"/>
            <param name="lang" value="{$lang}"/>
            <param name="tocDepth" value="1"/>
            <param name="contextPath" value="{$contextPath}"/>
            <param name="docUri" value="{$uri}"/>
        </parameters>
    )

(: XSLT for removing unnecessary/disturbing head tags, e.g. meta, title, link - because those end up breaking CSS in other windows:)
let $xsl := eutil:getDoc($eutil:xsltBase || '/edirom_removeHead.xsl')
let $doc :=
    transform:transform($doc, $xsl,
        <parameters></parameters>
    )

(: Step 4: prefix all IDs and return the result :)
return
    transform:transform($doc, eutil:getDoc($eutil:xsltBase || '/edirom_idPrefix.xsl'),
        <parameters>
            <param name="idPrefix" value="{$idPrefix}"/>
        </parameters>
    )