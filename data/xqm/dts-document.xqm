xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

 (:~
 : This module implements the document endpoint for the Distributed Text Services API.
 : It selects a citable unit or range from an MEI, TEI or X3D document, wraps the selection
 : in a dts:wrapper element together with the context it needs, and returns it as XML, HTML
 : or JSON (MEI only). The module contains no REST annotations; the endpoint function
 : dts-document:document is meant to be called by a route handler.
 :
 : @author Francesco Maccarini
 :)
module namespace dts-document = "http://www.edirom.de/api/dts-document";

(: IMPORTS ================================================================= :)

import module namespace edition = "http://www.edirom.de/xquery/edition" at "edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "eutil.xqm";
import module namespace errors = "http://www.edirom.de/xquery/errors" at "errors.xqm";
import module namespace dts-util = "http://www.edirom.de/api/dts-util" at "dts-util.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace dts = "https://w3id.org/dts/api#";
declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace tei = "http://www.tei-c.org/ns/1.0";
declare namespace system = "http://exist-db.org/xquery/system";
declare namespace transform = "http://exist-db.org/xquery/transform";
declare namespace xhtml = "http://www.w3.org/1999/xhtml";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace util = "http://exist-db.org/xquery/util";

(: VARIABLE DECLARATIONS ================================================== :)


(:~
 : Lists MEI elements that are preserved when they precede a selected sibling structure.
 :)
declare variable $dts-document:preserveIfPrecedingSiblingsMEIElements as xs:QName* := (
    QName("http://www.music-encoding.org/ns/mei", "scoreDef"),
    QName("http://www.music-encoding.org/ns/mei", "staffGrp"),
    QName("http://www.music-encoding.org/ns/mei", "staffDef"),
    QName("http://www.music-encoding.org/ns/mei", "layerDef"),
    QName("http://www.music-encoding.org/ns/mei", "clef"),
    QName("http://www.music-encoding.org/ns/mei", "clefGrp"),
    QName("http://www.music-encoding.org/ns/mei", "keySig"),
    QName("http://www.music-encoding.org/ns/mei", "keyAccid"),
    QName("http://www.music-encoding.org/ns/mei", "label"),
    QName("http://www.music-encoding.org/ns/mei", "meterSig"),
    QName("http://www.music-encoding.org/ns/mei", "meterSigGrp"),
    QName("http://www.music-encoding.org/ns/mei", "graphic")
);

(:~
 : Lists attributes whose referenced target elements should be followed.
 : In an xml response, the elements referenced by these attributes will be included in the result set of the document endpoint even if outside the selection wrapped by dts:wrapper.
 : In a json response, the references will be resolved and the referenced elements will be included in the result set of the document endpoint in place.
 :)
declare variable $dts-document:followReferenceAttributes as xs:QName* := (
    QName("", "facs")
);

(:~
 : Denotes the default HTML profile used when no profile is requested.
 :)
declare variable $dts-document:defaultHTMLProfile as xs:string := "edirom-text";

(:~
 : Maps HTML profile identifiers to the transformation parameters used for them.
 :)
declare variable $dts-document:htmlProfiles as map(xs:string, element(param)*) := map {
    "edirom-text": (
        <param name="footnoteBackLink" value="true"/>,
        <param name="autoHead" value="false"/>,
        <param name="autoToc" value="false"/>,
        <param name="numberHeadings" value="false"/>
    ),
    "edirom-help": (
        <param name="tocDepth" value="1"/>
    ),
    "edirom-header": ()
};

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Returns the parameter nodes for the requested HTML profile.
 :
 : @param $htmlProfile The requested HTML profile name
 : @return The parameters associated with the requested profile
 : @error errors:InvalidParametersError if the profile is empty or not supported
 :)
declare function dts-document:htmlProfileParameters(
    $htmlProfile as xs:string?
) as element(param)* {
    let $profile :=
        if ($htmlProfile and map:contains($dts-document:htmlProfiles, $htmlProfile)) then
            $htmlProfile
        else
            error($errors:INVALID_PARAMETERS, "The specified HTML profile is not supported. Supported profiles are: " || string-join(map:keys($dts-document:htmlProfiles), ", ") || ". Specified profile: " || $htmlProfile)
    return
        map:get($dts-document:htmlProfiles, $profile)
};

(:~
 : Returns the language to render HTML in: an explicitly requested 'lang' wins, otherwise the
 : configured application language is used.
 :
 : Without this the language replacement stylesheet is handed "" whenever the caller omits 'lang'
 : (which the frontend always does), finds no 'edirom-lang-.xml', and silently falls back to
 : 'edirom-lang-en.xml' — so a German edition renders English interface terms.
 :
 : @param $htmlParameters The HTML parameters of the request
 : @return The language key
 :)
declare function dts-document:htmlLanguage(
    $htmlParameters as map(xs:string, xs:string)
) as xs:string {
    if (map:contains($htmlParameters, "lang") and map:get($htmlParameters, "lang") ne "") then
        map:get($htmlParameters, "lang")
    else
        edition:getLanguage('')
};

(:~
 : Wraps the selected nodes in place while preserving any required surrounding or referenced content.
 : Besides the selection, the always preserved elements (headers), elements referenced through
 : the followed reference attributes, measures referencing selected zones, and preceding
 : sibling elements such as scoreDef are kept.
 :
 : @param $selection The selected elements to wrap
 : @param $document The source document containing the selection
 : @return The wrapped document fragment with the selected content kept in its original location and any required context preserved outside the wrapper
 : @see dts-document:referenceClosure
 : @see dts-document:copySelection
 :)
declare function dts-document:wrapSelection(
    $selection as element()*,
    $document as node()
) as node()? {
    let $alwaysPreserved := $document//*[node-name(.) = $dts-util:alwaysPreserveMEIElements or node-name(.) = $dts-util:alwaysPreserveTEIElements]
    let $baseFullCopyNodes := ($selection, $alwaysPreserved)
    let $referencedNodes := dts-document:referenceClosure($document, $baseFullCopyNodes)
    let $referencingMeasures := dts-document:getMeasuresReferencingSelectedZones($document, $selection)
    let $preserveIfPrecedingSiblings := dts-document:preserveIfPrecedingSiblingNodes(($referencedNodes, $referencedNodes/ancestor::*, $referencingMeasures, $referencingMeasures))
    let $fullCopyNodes := dts-document:referenceClosure($document, ($referencedNodes, $referencingMeasures, $preserveIfPrecedingSiblings))
    let $keptNodes := ($fullCopyNodes, $fullCopyNodes/ancestor::*)
    return
        dts-document:copySelection($document/*, $selection, $fullCopyNodes, $keptNodes)
};

(:~
 : Tests whether a node matches one of the supplied candidate nodes by identity or XML id.
 : This is used while copying and wrapping a selection.
 :
 : @param $node The node to test
 : @param $candidates The candidate nodes to compare against
 : @return `true()` when the node matches a candidate, otherwise `false()`
 :)
declare function dts-document:matchesNode(
    $node as element(),
    $candidates as element()*
) as xs:boolean {
    some $candidate in $candidates
        satisfies $node is $candidate
        or (
            $node/@xml:id
            and $candidate/@xml:id
            and string($node/@xml:id) eq string($candidate/@xml:id)
        )
};

(:~
 : Collects sibling elements that must be preserved because they precede the kept nodes.
 : Only the MEI elements listed in $dts-document:preserveIfPrecedingSiblingsMEIElements are collected.
 :
 : @param $keptNodes The nodes that remain in the wrapped result
 : @return The preceding sibling nodes that need to be preserved
 :)
declare function dts-document:preserveIfPrecedingSiblingNodes(
    $keptNodes as element()*
) as element()* {
    $keptNodes/preceding-sibling::*[node-name(.) = $dts-document:preserveIfPrecedingSiblingsMEIElements]
};

(:~
 : Recursively includes referenced nodes in the result set until no new references remain.
 :
 : @param $document The source document
 : @param $nodes The initial nodes to expand
 : @return The closure of the supplied nodes and their referenced targets
 : @see dts-document:localReferenceIds
 :)
declare function dts-document:referenceClosure(
    $document as node(),
    $nodes as element()*
) as element()* {
    let $referencedIds := dts-document:localReferenceIds($nodes)
    let $referencedNodes := $document/id($referencedIds)
    let $newNodes := $referencedNodes except $nodes
    return
        if (empty($newNodes)) then
            $nodes
        else
            dts-document:referenceClosure($document, ($nodes, $referencedNodes))
};

(:~
 : Extracts local reference identifiers from the supplied nodes and their attributes.
 : Only the attributes listed in $dts-document:followReferenceAttributes are inspected.
 :
 : @param $nodes The nodes from which to collect references
 : @return The distinct local reference ids found in the selected attributes
 :)
declare function dts-document:localReferenceIds(
    $nodes as element()*
) as xs:string* {
    distinct-values(
        for $attribute in ($nodes/@*, $nodes//@*)[node-name(.) = $dts-document:followReferenceAttributes]
        return dts-document:localReferenceIdsFromAttributes($attribute)
    )
};

(:~
 : Extracts local reference identifiers from a sequence of attributes.
 : Each whitespace-separated token starting with "#" and containing a valid identifier is returned without the "#".
 :
 : @param $attributes The attributes to inspect for fragment references
 : @return The distinct local reference ids found in those attributes
 :)
declare function dts-document:localReferenceIdsFromAttributes(
    $attributes as attribute()*
) as xs:string* {
    distinct-values(
        for $attribute in $attributes
        for $token in tokenize(normalize-space(string($attribute)), "\s+")
        where starts-with($token, "#") and matches(substring($token, 2), "^[A-Za-z_][A-Za-z0-9_.-]*$")
        return substring($token, 2)
    )
};

(:~
 : Copies a selection tree while retaining the required nodes and wrapping selected children.
 : Nodes to be copied in full are returned as they are, kept nodes are recreated shallowly
 : with their attributes, and all other elements are dropped.
 :
 : @param $node The current node in the source tree
 : @param $selection The selected elements to copy
 : @param $fullCopyNodes Nodes that should be reproduced in full
 : @param $keptNodes Nodes that should be retained as context
 : @return The copied node tree for the selection
 : @see dts-document:copySelectedChildren
 :)
declare function dts-document:copySelection(
    $node as node(),
    $selection as element()*,
    $fullCopyNodes as element()*,
    $keptNodes as element()*
) as node()* {
    typeswitch ($node)
        case element() return
            if (dts-document:matchesNode($node, $fullCopyNodes)) then
                $node
            else if (dts-document:matchesNode($node, $keptNodes)) then
                element { node-name($node) } {
                    namespace { "xlink" } { "http://www.w3.org/1999/xlink" },
                    $node/@*,
                    dts-document:copySelectedChildren($node, $selection, $fullCopyNodes, $keptNodes)
                }
            else
                ()
        default return
            $node
};

(:~
 : Copies the children of a node and wraps the first selected child with a DTS wrapper.
 : The wrapper contains the whole selection; the other selected children are omitted
 : to avoid duplicates.
 :
 : @param $node The parent element whose children are being processed
 : @param $selection The selected elements to expose
 : @param $fullCopyNodes Nodes that should be reproduced in full
 : @param $keptNodes Nodes that should be retained as context
 : @return The copied child nodes with wrappers where needed
 :)
declare function dts-document:copySelectedChildren(
    $node as element(),
    $selection as element()*,
    $fullCopyNodes as element()*,
    $keptNodes as element()*
) as node()* {
    for $child in $node/node()
    let $selectedChildren := $child/self::element()[dts-document:matchesNode(., $selection)]
    let $isFirstSelectedChild :=
        exists($selectedChildren)
        and empty($child/preceding-sibling::*[dts-document:matchesNode(., $selection)])
    return
        if ($isFirstSelectedChild) then
            <dts:wrapper xmlns:dts="https://w3id.org/dts/api#">{
                $selection
            }</dts:wrapper>
        else if (exists($selectedChildren)) then
            ()
        else
            dts-document:copySelection($child, $selection, $fullCopyNodes, $keptNodes)
};

(:~
 : Finds measures that reference the selected zones and therefore need to be preserved.
 :
 : @param $document The source document
 : @param $selection The selected elements, potentially including zones
 : @return The measures that reference the selected zones
 :)
declare function dts-document:getMeasuresReferencingSelectedZones(
    $document as node(),
    $selection as element()*
) as element()* {
    for $zone in ($selection[self::mei:zone[@type = 'measure']] | $selection//mei:zone[@type = 'measure'])
    let $zoneRef := concat('#', $zone/@xml:id)
    (:
        The first predicate with `contains` is just a rough estimate to narrow down the result set.
        It uses the index and is fast while the second (exact) predicate is generally too slow
    :)
    let $measures := $document//mei:measure[contains(@facs, $zoneRef)][$zoneRef = tokenize(@facs, '\s+')]
    return
        $measures
};

(:~
 : Selects content according to the supplied parameters and wraps it for DTS output.
 :
 : @param $document The source document
 : @param $ref An optional reference to select a single unit
 : @param $start The optional start reference of a range
 : @param $end The optional end reference of a range
 : @param $citationTree The citation tree used to validate the selection
 : @return The wrapped selection ready for output
 : @see dts-document:selectElementOrRange
 : @see dts-document:wrapSelection
 :)
declare function dts-document:selectAndWrap(
    $document as node(),
    $ref as xs:string?,
    $start as xs:string?,
    $end as xs:string?,
    $citationTree as element(citeStructure)*
) as node()* {
    let $selection := dts-document:selectElementOrRange($document, $ref, $start, $end, $citationTree)
    return
        dts-document:wrapSelection($selection, $document)
};

(:~
 : Selects document content from a reference or range, expanding TEI page
 : selections to the requested page content.
 :
 : @param $document The source document
 : @param $ref An optional reference to select a single unit
 : @param $start The optional start reference of a range
 : @param $end The optional end reference of a range
 : @param $citationTree The citation tree used to validate the selection
 : @return The selected nodes or page content
 : @see dts-util:selectRef
 : @see dts-util:selectRange
 : @see dts-util:selectTEIPages
 :)
declare function dts-document:selectElementOrRange(
    $document as node(),
    $ref as xs:string?,
    $start as xs:string?,
    $end as xs:string?,
    $citationTree as element(citeStructure)*
) as node()* {
    let $resolvedSelection :=
        if ($ref) then
            dts-util:selectRef($document, $ref, $citationTree)
        else if ($start and $end) then
            dts-util:selectRange($document, $start, $end, $citationTree)
        else
            map { "selectedNodes": (), "startNode": (), "endNode": () }
    let $selection := $resolvedSelection?selectedNodes
    let $startBoundary := $resolvedSelection?startNode
    let $endBoundary := $resolvedSelection?endNode
    return
        if (
            exists($startBoundary)
            and node-name($startBoundary[1]) eq QName("http://www.tei-c.org/ns/1.0", "pb")
            and (empty($endBoundary) or node-name($endBoundary[1]) eq QName("http://www.tei-c.org/ns/1.0", "pb"))
        ) then
            dts-util:selectTEIPages($document, $startBoundary, $endBoundary)
        else
            $selection
};

(:~
 : Checks whether the supplied media type can be used with the document namespace.
 : An empty media type is always compatible.
 :
 : @param $mediaType The requested media type
 : @param $namespace The document namespace identifier
 : @return `true()` when the media type is compatible, otherwise `false()`
 :)
declare function dts-document:isMediaTypeCompatible(
    $mediaType as xs:string?,
    $namespace as xs:string
) as xs:boolean {
    if (not($mediaType)) then
        true()
    else if ($namespace eq "mei") then
        contains($mediaType, "application/xml")
        or contains($mediaType, "text/xml")
        or contains($mediaType, "application/mei+xml")
        or contains($mediaType, "text/html")
        or contains($mediaType, "application/json")
    else if ($namespace eq "tei") then
        contains($mediaType, "application/xml") or contains($mediaType, "text/xml") or contains($mediaType, "application/tei+xml") or contains($mediaType, "text/html")
    else if ($namespace eq "edirom") then
        contains($mediaType, "application/xml") or contains($mediaType, "text/xml")
    else if ($namespace eq "x3d") then
        contains($mediaType, "application/xml") or contains($mediaType, "text/xml") or $mediaType eq "model/x3d+xml"
    else
        false()
};

(:~
 : Checks whether a resource is a citation file within an installed application.
 : Only plain paths of the form `xmldb:exist:///db/apps/.../CITATION.cff` are accepted;
 : queries, fragments and relative path segments are rejected.
 :
 : @param $resource The resource identifier to check
 : @return `true()` for an application-level CITATION.cff resource
 :)
declare function dts-document:isCitationResource(
    $resource as xs:string?
) as xs:boolean {
    $resource
    and starts-with($resource, "xmldb:exist:///db/apps/")
    and ends-with($resource, "/CITATION.cff")
    and not(contains($resource, "?"))
    and not(contains($resource, "#"))
    and not(contains($resource, "/../"))
    and not(contains($resource, "/./"))
};

(:~
 : Loads a citation file as UTF-8 text without XML parsing or transformation.
 :
 : @param $resource The citation file resource identifier
 : @return The citation file contents
 : @error errors:UnsupportedDocumentFormatError if the resource is not an application-level CITATION.cff file
 : @error errors:NotFoundError if the citation file does not exist
 : @see dts-document:isCitationResource
 :)
declare function dts-document:citation(
    $resource as xs:string?
) as xs:string {
    if (not(dts-document:isCitationResource($resource))) then
        error($errors:UNSUPPORTED_DOCUMENT_FORMAT, "Only application-level CITATION.cff resources can be returned as text.")
    else if (util:binary-doc-available($resource)) then
        util:binary-to-string(util:binary-doc($resource), "UTF-8")
    else
        error($errors:NOT_FOUND, "The requested citation resource was not found.")
};

(:~
 : Transforms a TEI document fragment into HTML using the configured XSLT pipeline.
 : The pipeline removes the DTS wrapper, replaces language-dependent terms, converts TEI to HTML
 : (with the stylesheet from the xml-stylesheet instruction if present) and adds the ID prefix.
 : The HTML profile determines additional stylesheet parameters.
 :
 : @param $xml The TEI source document fragment
 : @param $resource The resource identifier used for the transformation context
 : @param $xslInstruction An optional stylesheet processing instruction
 : @param $htmlParameters The HTML rendering parameters, e.g. "lang", "idPrefix" and "htmlProfile"
 : @return The transformed HTML fragment
 : @error errors:InvalidParametersError if the HTML profile is not supported
 : @see dts-document:htmlProfileParameters
 : @see dts-document:htmlLanguage
 :)
declare function dts-document:transformTEIToHTML(
    $xml as node(),
    $resource as xs:string?,
    $xslInstruction as processing-instruction()?,
    $htmlParameters as map(xs:string, xs:string)
) as element() {
    let $doc := $xml
    let $xslInstruction :=
        for $i in fn:serialize($xslInstruction, ())
        return
            if (matches($i, 'type="text/xsl"')) then
            (substring-before(substring-after($i, 'href="'), '"'))
        else
            ()

    (: Remove DTS wrapper :)
    let $xslUnwrap := eutil:getDoc($eutil:xsltBase || '/removeDtsWrapper.xsl')
    let $doc := transform:transform($doc, $xslUnwrap, <parameters/>)

    (: Unpack html parameters :)
    let $lang := dts-document:htmlLanguage($htmlParameters)
    let $idPrefix := if (map:contains($htmlParameters, "idPrefix")) then map:get($htmlParameters, "idPrefix") else ""
    let $htmlProfile := if (map:contains($htmlParameters, "htmlProfile")) then map:get($htmlParameters, "htmlProfile") else $dts-document:defaultHTMLProfile

    let $contextPath := request:get-scheme()|| "://" || request:get-server-name() || ":" || request:get-server-port() || request:get-context-path()

    (: Apply language replacement stylesheet to replace language-dependent elements :)
    let $xslLang := eutil:getDoc($eutil:xsltBase || '/edirom_langReplacement.xsl')
    let $doc := 
        transform:transform($doc, $xslLang,
            <parameters>
                <param name="base" value="{concat($eutil:xsltBase, '/')}"/>
                <param name="lang" value="{$lang}"/>
            </parameters>
        )

    (: Apply stylesheet to convert TEI to HTML :)
    let $xslConvert :=
        if ($xslInstruction) then
            ($xslInstruction)
        else
            eutil:getDoc($eutil:xsltBase || '/tei/profiles/edirom-body/teiBody2HTML.xsl')

    let $standardParams := (
        (: parameters for teiBody2HTML stylesheet :)
        <param name="lang" value="{$lang}"/>,
        <param name="docUri" value="{$resource}"/>,
        <param name="contextPath" value="{$contextPath}"/>,
        <param name="base" value="{$eutil:xsltBase}"/>,
        (: parameters for the TEI Stylesheets :)
        <param name="documentationLanguage" value="{$lang}"/>,
        <param name="pageLayout" value="CSS"/>
    )
    let $profileParameters := dts-document:htmlProfileParameters($htmlProfile)
    let $params := ($standardParams, $profileParameters)

    let $doc := transform:transform($doc, $xslConvert, <parameters>{$params}</parameters>)

    (: TODO: To be moved to the frontend: Do a second transformation to add edirom online ID prefixes for unique ID values if object is open multiple times :)
    let $xslPrefix := eutil:getDoc($eutil:xsltBase || '/edirom_idPrefix.xsl')

    let $params := (
        <param name="idPrefix" value="{$idPrefix}"/>
    )
    let $doc := transform:transform($doc, $xslPrefix, <parameters>{$params}</parameters>)

    return
        $doc
};

(:~
 : Converts a document header to HTML for display in the application.
 : The DTS wrapper is removed first; MEI and TEI headers use their own stylesheets.
 :
 : @param $xml The header XML to transform
 : @param $namespace The document namespace identifier
 : @param $htmlParameters The HTML rendering parameters
 : @return The transformed HTML header fragment
 : @error errors:UnsupportedDocumentFormatError if the namespace is neither MEI nor TEI
 :)
declare function dts-document:transformHeaderToHTML(
    $xml as node(),
    $namespace as xs:string?,
    $htmlParameters as map(xs:string, xs:string)
) as element() {
    let $doc := $xml

    (: Remove DTS wrapper :)
    let $xslUnwrap := eutil:getDoc($eutil:xsltBase || '/removeDtsWrapper.xsl')
    let $doc := transform:transform($doc, $xslUnwrap, <parameters/>)

    (: Unpack html parameters :)
    let $lang := dts-document:htmlLanguage($htmlParameters)

    (: Convert to HTML :)
    let $xslConvert :=
        if ($namespace eq "mei") then
            eutil:getDoc($eutil:xsltBase || '/meiHead2HTML.xsl')
        else if ($namespace eq "tei") then
            eutil:getDoc($eutil:xsltBase || '/tei/profiles/edirom-header/teiHeader2HTML.xsl')
        else
            error($errors:UNSUPPORTED_DOCUMENT_FORMAT, "The header cannot be converted to HTML for the requested document format. Namespace: " || $namespace)
    let $parameters := (
        <param name="base" value="{$eutil:xsltBase || '/'}"/>,
        <param name="lang" value="{$lang}"/>
    )
    let $doc := transform:transform($doc, $xslConvert, <parameters>{$parameters}</parameters>)

    return
        $doc

};

(:~
 : Converts an XML element into a map representation for JSON-style output.
 : Attributes become string entries, direct non-blank text becomes the entry "text",
 : and child elements are grouped by name into arrays of maps.
 :
 : @param $element The XML element to convert
 : @return A map representation of the supplied element
 :)
declare function local:to-map(
    $element as element()
) as map(*) {

    map:merge((
        (: Attributes :)
        for $attribute in $element/@*
        let $attributeName := node-name($attribute)
        let $key := $attributeName
        let $attributeValue := string($attribute)
        return
            map:entry(
                string($key),
                $attributeValue
            ),

        (: Direct text nodes :)
        let $textNodes := $element/text()[normalize-space(.)]
        where exists($textNodes)
        return
            map:entry(
                "text",
                string-join(
                    for $textNode in $textNodes
                    return string($textNode),
                    ""
                )
            ),

        (: Child elements, grouped by name :)
        for $key in distinct-values($element/*/node-name(.))
        let $children := $element/*[node-name(.) = $key]
        let $values :=
            for $child in $children
            return
                local:to-map($child)

        return
            map:entry(
                string($key),
                array { $values }
            )
    ))
};

(:~
 : Selects the root-level citation tree elements from the supplied XML document.
 : These are the elements matched by the first top-level citation structure, from the
 : first to the last match, including the siblings in between.
 :
 : @param $xml The source document
 : @param $citationTree The citation tree to evaluate
 : @return The selected citation-tree root elements
 : @error errors:InvalidParametersError if the first and last match do not share a parent or are in the wrong order
 : @see dts-util:findCiteStructureMatches
 :)
declare function dts-document:selectCitationTreeRootElements(
    $xml as node(),
    $citationTree as element(citeStructure)*
) as element()* {
    let $topLevel := $citationTree[1]
    let $selection := dts-util:findCiteStructureMatches($xml, $topLevel)
    let $startNode := $selection[1]
    let $endNode := $selection[last()]
    let $start := $startNode/@xml:id
    let $end := $endNode/@xml:id
    return
        if ($start eq $end) then
            $startNode
        else if (not($startNode/parent::* is $endNode/parent::*)) then
            error($errors:INVALID_PARAMETERS, "The citation tree does not match the document structure.")
        else if ($startNode << $endNode) then
            (
                $startNode,
                $startNode/following-sibling::*[
                    . << $endNode
                ],
                $endNode
            )
        else
            error($errors:INVALID_PARAMETERS, "The citation tree does not match the document structure.")
};

(:~
 : Ensures that the supplied document contains a dts:wrapper element.
 : If no wrapper is present, the whole citation tree is selected and wrapped in a dts:wrapper element.
 :
 : @param $xml The source document
 : @param $citationTree The citation tree used to determine the wrapping
 : @return The document, wrapped if necessary
 : @error errors:InvalidParametersError if the citation tree matches no elements in the document
 : @see dts-document:selectCitationTreeRootElements
 : @see dts-document:wrapSelection
 :)
declare function dts-document:enforceWrapping(
    $xml as node(),
    $citationTree as element(citeStructure)*
) as node() {
    if (exists($xml//dts:wrapper)) then
        $xml
    else
        let $selection := dts-document:selectCitationTreeRootElements($xml, $citationTree)
        return
            if (exists($selection)) then
                dts-document:wrapSelection($selection, $xml)
            else
                error($errors:INVALID_PARAMETERS, "The citation tree specified for this document does not match any elements in the document. Citation tree: " || string-join($citationTree/@xml:id, ", "))
};

(:~
 : Converts the wrapped subtree of an MEI element into a map representation for JSON output.
 :
 : @param $xml The MEI element
 : @return A map representation of the wrapped subtree
 : @see local:to-map
 :)
declare function dts-document:wrappedMEIToMap(
    $xml as node()
) as map(*) {
    let $wrapped := $xml//dts:wrapper
    let $documentMap := local:to-map($wrapped)
    return $documentMap
};

(:~
 : Prepares MEI content for JSON output by adding any required attributes and
 : expanding configured reference attributes into elements containing copies
 : of their referenced targets. The work is done by the stylesheet edirom_processMEIForJSONOutput.xsl.
 :
 : @param $xml The source MEI document
 : @param $addMeasuresToZones Whether measure information should be attached to zones in the output
 : @param $followReferenceAttributes Attribute QNames whose whitespace-separated
 : fragment references are expanded into copied target elements
 : @return The processed document suitable for JSON output
 :)
declare function dts-document:processForJSON(
    $xml as node(),
    $addMeasuresToZones as xs:boolean,
    $followReferenceAttributes as xs:QName*
) as node() {
    let $xslAddAttributes := eutil:getDoc($eutil:xsltBase || '/edirom_processMEIForJSONOutput.xsl')

    let $followReferenceAttributesStrings := for $attr in $followReferenceAttributes return string($attr)

    let $params := (
        <param name="addMeasuresToZones" value="{$addMeasuresToZones}"/>,
        <param name="followReferenceAttributes" value="{$followReferenceAttributesStrings}"/>
    )

    let $doc := transform:transform($xml, $xslAddAttributes, <parameters>{$params}</parameters>)
    return
        $doc
};

(:~
 : Returns the requested document representation for the supplied selection and output format.
 :
 : The parameters are validated first. A "text/plain" request returns a citation file. Otherwise
 : the resource is loaded, the missing xml:id attributes are generated (except for X3D), and the
 : selection is made and wrapped. The output is then produced according to the media type:
 : X3D as XML, XML (optionally unwrapped), HTML for TEI documents or for the header profile, or
 : JSON for MEI documents.
 :
 : @param $resource The resource identifier to load
 : @param $ref An optional reference to select a single unit
 : @param $start The optional start reference of a range
 : @param $end The optional end reference of a range
 : @param $tree The optional citation tree identifier to use
 : @param $mediaType The requested output media type
 : @param $htmlParameters HTML rendering parameters for the response, e.g. "lang", "idPrefix" and "htmlProfile"
 : @param $xmlParameters XML output parameters; the key "unwrap" set to true removes the DTS wrapper
 : @return The document content in the requested representation
 : @error errors:InvalidParametersError if ref is combined with start or end, only one of start and end is given, or a text/plain request uses selection parameters
 : @error errors:NotFoundError if the resource or the citation file is not found
 : @error errors:UnsupportedMediaTypeError if the media type is incompatible with the document format or not supported
 : @error errors:UnsupportedDocumentFormatError if the document format is not supported
 :)
declare function dts-document:document(
    $resource as xs:string?,
    $ref as xs:string?,
    $start as xs:string?,
    $end as xs:string?,
    $tree as xs:string?,
    $mediaType as xs:string?,
    $htmlParameters as map(xs:string, xs:string),
    $xmlParameters as map(*)
) as item() {
    if ($ref and ($start or $end)) then
        error($errors:INVALID_PARAMETERS, "The 'ref' parameter cannot be used together with 'start' or 'end'.")
    else if (($start and not($end)) or ($end and not($start))) then
        error($errors:INVALID_PARAMETERS, "Both 'start' and 'end' parameters must be provided together.")
    else if ($mediaType eq "text/plain") then
        if ($ref or $start or $end) then
            error($errors:INVALID_PARAMETERS, "Text resources do not support document selection parameters.")
        else
            dts-document:citation($resource)
    else
        let $resource := dts-util:resolveSpecialResourceAlias($resource)
        let $isX3d := ends-with(lower-case($resource), ".x3d")
        let $document := eutil:getDoc($resource)/root()
        let $document :=
            if ($document) then
                if ($isX3d) then
                    $document
                else
                    eutil:add-xml-ids($document)
            else
                error($errors:NOT_FOUND, "The requested resource was not found.")
        let $namespace :=
            if ($isX3d) then
                "x3d"
            else
                eutil:getNamespace($document/*)
        let $citationTree :=
            if ($isX3d) then
                ()
            else
                dts-util:selectCitationTree($document, $tree)
        let $mediaTypeCompatible := dts-document:isMediaTypeCompatible($mediaType, $namespace)
        let $outputXmlRaw :=
            if (not($mediaTypeCompatible)) then
                error($errors:UNSUPPORTED_MEDIA_TYPE, "The requested media type is not compatible with the document format. Media type: " || $mediaType || ", Namespace: " || $namespace)
            else if (not($ref) and not($start) and not($end) and $mediaType eq "application/json") then
                dts-document:enforceWrapping($document, $citationTree)
            else if (not($ref) and not($start) and not($end)) then
                $document/*
            else if ($namespace eq "mei" or $namespace eq "tei") then
                dts-document:selectAndWrap($document, $ref, $start, $end, $citationTree)
            else
                error($errors:UNSUPPORTED_DOCUMENT_FORMAT, "The format of the requested document is not supported. Namespace: " || $namespace )

        (: TODO: transformations should be applied here only when edirom output is requested :)
        let $xslPrepare := eutil:getDoc($eutil:xsltBase || '/edirom_prepareAnnotsForRendering.xsl')
        let $outputXml :=
            if ($isX3d) then
                $outputXmlRaw
            else
                transform:transform($outputXmlRaw, $xslPrepare, <parameters/>)

        let $output :=
            if ($isX3d and $mediaType eq "model/x3d+xml") then
                serialize($outputXml, map {
                    "method": "xml",
                    "omit-xml-declaration": true()
                })
            else if ($isX3d) then
                (: generic XML request (e.g. the XML view): return the node —
                 : a pre-serialized string would get entity-escaped again by
                 : the response serializer :)
                document { $outputXml }
            else if (contains($mediaType, "xml") and map:contains($xmlParameters, "unwrap") and map:get($xmlParameters, "unwrap") eq true()) then
                (: Remove DTS wrapper :)
                let $xslUnwrap := eutil:getDoc($eutil:xsltBase || '/removeDtsWrapper.xsl')
                let $outputXml := transform:transform($outputXml, $xslUnwrap, <parameters/>)
                return
                    document { $outputXml }
            else if (contains($mediaType, "xml")) then
                document { $outputXml }
            else if (contains($mediaType, "html") and (map:contains($htmlParameters, "htmlProfile")) and map:get($htmlParameters, "htmlProfile") eq "edirom-header") then
                document { dts-document:transformHeaderToHTML($outputXml, $namespace, $htmlParameters) }
            else if ($namespace eq "tei" and contains($mediaType, "html")) then
                let $xslInstruction := $document//processing-instruction(xml-stylesheet)
                return
                    document { dts-document:transformTEIToHTML($outputXml, $resource, $xslInstruction, $htmlParameters) }
            else if ($namespace eq "mei" and contains($mediaType, "json")) then
                let $addMeasuresToZones :=
                    if (dts-util:isInCitationTree(element mei:measure { }, $citationTree)) then
                        false()
                    else
                        true()
                let $processedXML := dts-document:processForJSON($outputXml, $addMeasuresToZones, $dts-document:followReferenceAttributes)
                return
                    dts-document:wrappedMEIToMap($processedXML)
            else
                error($errors:UNSUPPORTED_MEDIA_TYPE, "The requested media type is not supported. Media type: " || $mediaType || ", Namespace: " || $namespace || ", Ref: " || $ref)
        return
            $output
};