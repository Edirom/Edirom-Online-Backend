xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : This module provides common functions for the Distributed Text Services API.
 : It handles citation trees (loading, selection, matching), the selection of citable units,
 : references and ranges, and the construction of URI templates for the collection,
 : navigation and document endpoints.
 :
 : @author Francesco Maccarini
 :)
module namespace dts-util = "http://www.edirom.de/api/dts-util";

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "eutil.xqm";
import module namespace errors = "http://www.edirom.de/xquery/errors" at "errors.xqm";

declare namespace tei = "http://www.tei-c.org/ns/1.0";
declare namespace transform = "http://exist-db.org/xquery/transform";

(: VARIABLE DECLARATIONS ================================================== :)

(:~
 : Maps special resource aliases to internal application resources.
 :)
declare variable $dts-util:specialResourcesAliases as map(xs:string, xs:string) := map {
    "help_en": "xmldb:exist:///db/apps/Edirom-Online-Backend/help/help_en.xml",
    "help_de": "xmldb:exist:///db/apps/Edirom-Online-Backend/help/help_de.xml"
}; (: TODO: this is a temporary solution.
    There should be a collection also.
    Make them available to collection and navigation endopoints. :)

(:~
 : Lists MEI elements that must always be preserved for every endpoint request.
 :)
declare variable $dts-util:alwaysPreserveMEIElements as xs:QName* := (
    QName("http://www.music-encoding.org/ns/mei", "meiHead")
);

(:~
 : Lists TEI elements that must always be preserved for every endpoint request.
 :)
declare variable $dts-util:alwaysPreserveTEIElements as xs:QName* := (
    QName("http://www.tei-c.org/ns/1.0", "teiHeader")
);

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Returns all standard citation trees for the namespace of a document.
 : The trees are read from the file `data/trees/citationTrees[NAMESPACE].xml` of the application.
 :
 : @param $document The document for which to retrieve the citation trees.
 : @return The citation tree elements defined for the document namespace.
 :)
declare function dts-util:getCitationTrees($document as node()) as element(citeStructure)* {
    let $namespace := eutil:getNamespace($document/*)
    return
        eutil:getDoc(
            $eutil:app-root || '/data/trees/citationTrees' || upper-case($namespace) || '.xml'
        )/refsDecl/citeStructure
};

(:~
 : Resolves special resource aliases to their backing application resources.
 : Values that are not an alias are returned unchanged.
 :
 : @param $resource The requested resource identifier
 : @return The resolved resource URI
 :)
declare function dts-util:resolveSpecialResourceAlias(
    $resource as xs:string?
) as xs:string {
    if (map:contains($dts-util:specialResourcesAliases, $resource)) then
        map:get($dts-util:specialResourcesAliases, $resource)
    else
        $resource
};

(:~
 : Loads and selects a citation tree for the document, defaulting to the first
 : tree when no identifier or an empty identifier is supplied.
 :
 : @param $document The source document
 : @param $tree The requested citation tree identifier, if supplied
 : @return The selected citation tree
 : @error errors:InvalidParametersError if no citation tree with the requested identifier exists for the document
 :)
declare function dts-util:selectCitationTree(
    $document as node(),
    $tree as xs:string?
) as element(citeStructure)* {
    let $citationTrees := dts-util:getCitationTrees($document)
    return
        if (not($tree)) then
            $citationTrees[1]
        else
            let $selected := $citationTrees[@xml:id = $tree]
            return
                if (exists($selected)) then
                    $selected
                else
                    error($errors:INVALID_PARAMETERS, "The requested citation tree '" || $tree || "' does not exist for this resource.")
};

(:~
 : Selects nodes from the document only for those references that are actually covered by the supplied citation structure.
 : Only structures whose @use is an attribute reference (e.g. "@xml:id") are considered.
 :
 : @param $document The source document
 : @param $ref The reference value to resolve
 : @param $citationTree The citation tree used to locate matching nodes
 : @return The selected elements covered by the supplied citation structure
 :)
declare function dts-util:selectBasedOnCiteStructure(
    $document as node(),
    $ref as xs:string?,
    $citationTree as element(citeStructure)*
) as element()* {
    let $citeStructures := ($citationTree, $citationTree//citeStructure)
    for $citeStructure in $citeStructures
    let $match := normalize-space($citeStructure/@match)
    let $use := normalize-space($citeStructure/@use)
    let $selected :=
        if (not($match) or not($use) or not($ref)) then
            ()
        else
            let $attributeName :=
                if (starts-with($use, "@")) then
                    substring($use, 2)
                else
                    ()
            return
                if ($attributeName) then
                    dts-util:getCiteStructureMatches($document, $citeStructure)[
                        string(@*[string(node-name(.)) eq $attributeName]) = $ref
                    ][1]
                else
                    ()
    return
        $selected
};

(:~
 : Checks whether the supplied elements match a citation structure in the given citation tree.
 :
 : @param $elements The elements to test
 : @param $citationTree The citation tree to check against
 : @return `true()` when the elements are part of the citation tree, otherwise `false()`
 : @see dts-util:matchesCiteStructure
 :)
declare function dts-util:isInCitationTree(
    $elements as element()*,
    $citationTree as element(citeStructure)*
) as xs:boolean {
    some $citeStructure in ($citationTree, $citationTree//citeStructure)
        satisfies dts-util:matchesCiteStructure($elements, $citeStructure)
};

(:~
 : Tests whether a selection consists only of elements that should always be preserved.
 :
 : @param $elements The elements to test
 : @return `true()` if all supplied elements are in the list of always preserved elements, otherwise `false()`
 :)
declare function dts-util:isAlwaysPreservedSelection(
    $elements as element()*
) as xs:boolean {
    every $node in $elements satisfies node-name($node) = $dts-util:alwaysPreserveMEIElements or node-name($node) = $dts-util:alwaysPreserveTEIElements
};

(:~
 : Tests whether elements match a citation structure.
 : Detached elements, which have no parent, are compared by deep equality.
 :
 : @param $elements The elements to test
 : @param $citeStructure The citation structure definition
 : @return `true()` when the elements match, otherwise `false()`
 : @see dts-util:getCiteStructureMatches
 :)
declare function dts-util:matchesCiteStructure(
    $elements as element()*,
    $citeStructure as element(citeStructure)
) as xs:boolean {
    every $element in $elements
        satisfies
            let $isDetached := empty($element/parent::*)
            let $searchRoot :=
                if ($isDetached) then
                    document { $element }
                else
                    root($element)
            let $matches := dts-util:getCiteStructureMatches($searchRoot, $citeStructure)
            return
                some $match in $matches
                    satisfies $element is $match or ($isDetached and deep-equal($element, $match))
};

(:~
 : Checks whether an XPath match uses the supported path-expression grammar.
 : The grammar permits child and descendant paths, unions, and predicates that
 : compare an attribute to a string literal. It does not permit general XPath
 : functions or XQuery expressions.
 :
 : @param $match The XPath match expression
 : @param $isTopLevel Whether the expression belongs to a top-level structure
 : @return `true()` when the expression follows the supported grammar
 :)
declare function dts-util:isSupportedCiteStructureMatch(
    $match as xs:string,
    $isTopLevel as xs:boolean
) as xs:boolean {
    let $qname := "([A-Za-z_][A-Za-z0-9._-]*:)?[A-Za-z_][A-Za-z0-9._-]*"
    let $stringLiteral := "('[^']*'|""[^""]*"")"
    let $predicate :=
        "\s*\[\s*@" || $qname || "\s*=\s*" || $stringLiteral
        || "(\s+and\s+@" || $qname || "\s*=\s*" || $stringLiteral || ")*\s*\]"
    let $step := "((child|descendant)::)?" || $qname || "(" || $predicate || ")*"
    let $path := $step || "(\s*(//|/)\s*" || $step || ")*"
    let $alternative :=
        (if ($isTopLevel) then "(//|/)\s*" else "") || $path
    let $pattern := "^\s*" || $alternative || "(\s*\|\s*" || $alternative || ")*\s*$"
    return matches($match, $pattern)
};

(:~
 : Evaluates a citation structure's XPath match. Top-level structures are
 : evaluated against the document; nested structures are evaluated against
 : their parent citable element.
 :
 : @param $subtree The document for a top-level structure, or its matched parent for a nested structure
 : @param $citeStructure The citation structure definition
 : @return Element nodes selected by the citation structure's XPath expression
 : @error errors:InvalidCitationTreeError if a top-level match is not absolute, a nested match is not relative, or the expression is not supported
 : @see dts-util:isSupportedCiteStructureMatch
 :)
declare function dts-util:findCiteStructureMatches(
    $subtree as node(),
    $citeStructure as element(citeStructure)
) as element()* {
    let $match := string($citeStructure/@match)
    let $normalizedMatch := normalize-space($match)
    let $isTopLevel := empty($citeStructure/parent::citeStructure)
    let $expression :=
        "declare namespace mei = 'http://www.music-encoding.org/ns/mei'; "
        || "declare namespace tei = 'http://www.tei-c.org/ns/1.0'; "
        || $match
    let $context :=
        if ($isTopLevel) then
            root($subtree)
        else
            $subtree
    let $matches :=
        if (not($normalizedMatch)) then
            ()
        else if ($isTopLevel and not(starts-with($normalizedMatch, "/"))) then
            error($errors:INVALID_CITATION_TREE, "A top-level citeStructure match must be an absolute XPath expression: " || $match)
        else if (not($isTopLevel) and starts-with($normalizedMatch, "/")) then
            error($errors:INVALID_CITATION_TREE, "A nested citeStructure match must be relative to its parent: " || $match)
        else if (not(dts-util:isSupportedCiteStructureMatch($match, $isTopLevel))) then
            error($errors:INVALID_CITATION_TREE, "The citeStructure match uses an unsupported XPath expression: " || $match)
        else
            util:eval-with-context(
                $expression,
                <static-context/>,
                true(),
                $context
            )
    return
        $matches[self::element()]
};

(:~
 : Finds all elements selected by a citation structure, resolving each nested
 : match relative to elements selected by its parent structure.
 :
 : @param $document The document containing the citation structure matches
 : @param $citeStructure The citation structure to evaluate
 : @return Elements selected by the citation structure in its matched ancestor contexts
 : @see dts-util:findCiteStructureMatches
 :)
declare function dts-util:getCiteStructureMatches(
    $document as node(),
    $citeStructure as element(citeStructure)
) as element()* {
    if (empty($citeStructure/parent::citeStructure)) then
        dts-util:findCiteStructureMatches($document, $citeStructure)
    else
        for $parentMatch in dts-util:getCiteStructureMatches($document, $citeStructure/parent::citeStructure)
        return dts-util:findCiteStructureMatches($parentMatch, $citeStructure)
};

(:~
 : Selects a TEI page range between the supplied page breaks.
 : The document is reduced to the selected pages with an XSLT stylesheet.
 :
 : @param $document The source document
 : @param $startPb The starting page break element
 : @param $endPb The ending page break element, if present
 : @return The page content selected between the supplied boundaries
 :)
declare function dts-util:selectTEIPages(
    $document as node(),
    $startPb as node()*,
    $endPb as node()*
) as node()* {
    let $nextPb :=
        if ($endPb) then
            ($endPb/following::tei:pb)[1]
        else
            ($startPb/following::tei:pb)[1]
    let $pb1 := $startPb/@xml:id
    let $pb2 :=
        if ($nextPb) then
            $nextPb/@xml:id
        else
            ''
    let $commonAncestorID :=
        if ($nextPb) then
            ($startPb/ancestor-or-self::*[. intersect $nextPb/ancestor-or-self::*])[last()]/@xml:id
        else
            ($startPb/ancestor-or-self::*[. intersect (($document//text())[last()])/ancestor-or-self::*])[last()]/@xml:id
    let $reduced :=
        transform:transform($document, eutil:getDoc($eutil:xsltBase || '/reduceToPageById.xsl'),
            <parameters>
                <param name="pb1_id" value="{$pb1}"/>
                <param name="pb2_id" value="{$pb2}"/>
            </parameters>
        )
    return
        $reduced/descendant-or-self::*[@xml:id = $commonAncestorID]/*
};

(: Resolves a single citable unit using the same validation as a ref selection. :)
(:~
 : Resolves a single citable unit and validates it against the citation tree.
 : If no structure matches the reference, elements whose local name equals the reference are tried.
 :
 : @param $document The source document
 : @param $ref The reference identifying the citable unit
 : @param $citationTree The citation tree the unit must belong to
 : @param $allowAlwaysPreserved Whether elements that are always preserved (e.g. headers) are accepted outside the citation tree
 : @return The resolved citable unit elements
 : @error errors:NotFoundError if the unit matches no element, or is not part of the citation tree
 :)
declare function dts-util:resolveCitableUnit(
    $document as node(),
    $ref as xs:string,
    $citationTree as element(citeStructure)*,
    $allowAlwaysPreserved as xs:boolean
) as element()* {
    let $citeStructureSelection := dts-util:selectBasedOnCiteStructure($document, $ref, $citationTree)
    let $candidateSelection :=
        if ($citeStructureSelection) then
            $citeStructureSelection
        else
            $document//*[local-name() = $ref]
    return
        if (
            $candidateSelection and
            (dts-util:isInCitationTree($candidateSelection, $citationTree)
            or ($allowAlwaysPreserved and dts-util:isAlwaysPreservedSelection($candidateSelection)))
        ) then
            $candidateSelection
        else if ($candidateSelection) then
            error($errors:NOT_FOUND, "The selected citable units are not part of the citation tree specified for this document and are not part of the always preserved elements." || "Citation tree: " || string-join($citationTree/@xml:id, ", ") || ". Selected element: " || node-name($candidateSelection[1]) || ", Selected element @xml:id: " || $candidateSelection[1]/@xml:id)
        else
            error($errors:NOT_FOUND, "The specified citable units did not match any element in the document for the specified citation tree.")
};

(: Resolves the requested range endpoints once, preserving the exact boundary nodes. :)
(:~
 : Resolves the start and end of a range to their boundary nodes.
 : Both boundaries must be citable units of the citation tree.
 :
 : @param $document The source document
 : @param $start The reference of the range start
 : @param $end The reference of the range end
 : @param $citationTree The citation tree the boundaries must belong to
 : @return A map with the keys "startNode" and "endNode"
 : @error errors:InvalidParametersError if a boundary is not part of the citation tree
 : @error errors:NotFoundError if a boundary matches no element in the document
 :)
declare function dts-util:getRangeExtremes(
    $document as node(),
    $start as xs:string,
    $end as xs:string,
    $citationTree as element(citeStructure)*
) as map(*) {
    let $candidateStartNode := dts-util:selectBasedOnCiteStructure($document, $start, $citationTree)
    let $candidateEndNode := dts-util:selectBasedOnCiteStructure($document, $end, $citationTree)
    let $startNode :=
        if ($candidateStartNode and dts-util:isInCitationTree($candidateStartNode, $citationTree)) then
            $candidateStartNode[1]
        else if ($candidateStartNode) then
            error($errors:INVALID_PARAMETERS, "The selected start citable unit is not part of the citation tree specified for this document." || "Citation tree: " || string-join($citationTree/@xml:id, ", ") || ". Selected element: " || node-name($candidateStartNode[1]) || ", Selected element @xml:id: " || $candidateStartNode[1]/@xml:id)
        else
            error($errors:NOT_FOUND, "The specified start citable unit did not match any element in the document for the specified citation tree.")
    let $endNode :=
        if ($candidateEndNode and dts-util:isInCitationTree($candidateEndNode, $citationTree)) then
            $candidateEndNode[1]
        else if ($candidateEndNode) then
            error($errors:INVALID_PARAMETERS, "The selected end citable unit is not part of the citation tree specified for this document." || "Citation tree: " || string-join($citationTree/@xml:id, ", ") || ". Selected element: " || node-name($candidateEndNode[1]) || ", Selected element @xml:id: " || $candidateEndNode[1]/@xml:id)
        else
            error($errors:NOT_FOUND, "The specified end citable unit did not match any element in the document for the specified citation tree.")
    return map { "startNode": $startNode, "endNode": $endNode }
};

(: Selects the elements represented by resolved range extremes. :)
(:~
 : Selects the elements between and including the resolved range boundaries.
 : Page breaks may be at different levels; other boundaries must share the same parent.
 :
 : @param $startNode The resolved start node
 : @param $endNode The resolved end node
 : @param $start The reference of the range start, used in error messages
 : @param $end The reference of the range end, used in error messages
 : @return The elements of the range in document order
 : @error errors:InvalidParametersError if the start does not precede the end, or if non-page-break boundaries have different parents
 :)
declare function dts-util:selectRangeNodes(
    $startNode as element(),
    $endNode as element(),
    $start as xs:string,
    $end as xs:string
) as element()* {
    if (
        node-name($startNode) eq QName("http://www.tei-c.org/ns/1.0", "pb")
        and node-name($endNode) eq QName("http://www.tei-c.org/ns/1.0", "pb")
    ) then
        if ($startNode is $endNode) then
            $startNode
        else if ($startNode << $endNode) then
            ($startNode, $startNode/following::*[. << $endNode], $endNode)
        else
            error($errors:INVALID_PARAMETERS, "Invalid start and end citable units. The start node must come before the end node. Start: " || $start || ", End: " || $end)
    else if ($start eq $end) then
        $startNode
    else if (not($startNode/parent::* is $endNode/parent::*)) then
        error($errors:INVALID_PARAMETERS, "The start and end citable units must have the same parent, or be page break elements." || "Selected start element: " || node-name($startNode) || ", Selected start element @xml:id: " || $startNode/@xml:id || ". Selected end element: " || node-name($endNode) || ", Selected end element @xml:id: " || $endNode/@xml:id)
    else if ($startNode << $endNode) then
        ($startNode, $startNode/following-sibling::*[. << $endNode], $endNode)
    else
        error($errors:INVALID_PARAMETERS, "Invalid start and end citable units. The start node must come before the end node. Start: " || $start || ", End: " || $end)
};

(: Resolves and selects a ref request, retaining its selected node and boundary. :)
(:~
 : Resolves and selects the citable unit of a ref request.
 : Always preserved elements are accepted as well.
 :
 : @param $document The source document
 : @param $ref The reference identifying the citable unit
 : @param $citationTree The citation tree the unit must belong to
 : @return A map with the keys "selectedNodes", "startNode" and "endNode"; "endNode" is always empty
 : @see dts-util:resolveCitableUnit
 :)
declare function dts-util:selectRef(
    $document as node(),
    $ref as xs:string,
    $citationTree as element(citeStructure)*
) as map(*) {
    let $nodes := dts-util:resolveCitableUnit($document, $ref, $citationTree, true())
    return map { "selectedNodes": $nodes, "startNode": $nodes, "endNode": () }
};

(: Resolves and selects a range request, retaining its exact requested extremes. :)
(:~
 : Resolves and selects the citable units of a range request.
 :
 : @param $document The source document
 : @param $start The reference of the range start
 : @param $end The reference of the range end
 : @param $citationTree The citation tree the boundaries must belong to
 : @return A map with the keys "selectedNodes", "startNode" and "endNode"
 : @see dts-util:getRangeExtremes
 : @see dts-util:selectRangeNodes
 :)
declare function dts-util:selectRange(
    $document as node(),
    $start as xs:string,
    $end as xs:string,
    $citationTree as element(citeStructure)*
) as map(*) {
    let $extremes := dts-util:getRangeExtremes($document, $start, $end, $citationTree)
    let $startNode := $extremes?startNode
    let $endNode := $extremes?endNode
    let $selectedNodes := dts-util:selectRangeNodes($startNode, $endNode, $start, $end)
    return map {
        "selectedNodes": $selectedNodes,
        "startNode": $startNode,
        "endNode": $endNode
    }
};

(:~
 : Returns citation structures whose match expression selects the supplied node.
 : All matching structures are returned; ambiguous matches are not reduced to the first result.
 : Matching is performed by evaluating each structure's XPath expression.
 :
 : @param $node The selected element
 : @param $citationTree The citation trees to search, including their descendant structures
 : @return The matching citation structures, or an empty sequence when none match
 :)
declare function dts-util:getCiteStructureForNode(
    $node as element()*,
    $citationTree as element(citeStructure)*
) as element(citeStructure)* {
    let $citeStructures := ($citationTree, $citationTree//citeStructure)
    for $citeStructure in $citeStructures
    where dts-util:matchesCiteStructure($node[1], $citeStructure)
    return
        $citeStructure
};

(:~
 : Builds a URI template for the collection endpoint, explicitly assigning
 : parameters whose values are supplied.
 :
 : @param $baseURL The base URL of the application
 : @param $id The collection or resource identifier
 : @param $page The requested result page
 : @param $nav The requested navigation direction
 : @return The collection endpoint URI template
 :)
declare function dts-util:buildCollectionURI(
    $baseURL as xs:string,
    $id as xs:string?,
    $page as xs:integer?,
    $nav as xs:string?
) as xs:string {
    let $parameters := map {
        "id": $id,
        "page": $page,
        "nav": $nav
    }
    let $parameterNames := ("id", "page", "nav")
    let $assignedParameters :=
        for $parameterName in $parameterNames
        let $value := map:get($parameters, $parameterName)
        where exists($value) and string($value) ne ""
        return $parameterName || "=" || string($value)
    let $templateParameters :=
        for $parameterName in $parameterNames
        let $value := map:get($parameters, $parameterName)
        where empty($value) or string($value) eq ""
        return $parameterName
    return
        $baseURL || "/api/collection/"
        || (if (exists($assignedParameters)) then "?" || string-join($assignedParameters, "&amp;") else "")
        || (if (exists($templateParameters)) then "{" || (if (exists($assignedParameters)) then "&amp;" else "?") || string-join($templateParameters, ",") || "}" else "")
};

(:~
 : Builds a URI template for the navigation endpoint, explicitly assigning
 : parameters whose values are supplied.
 :
 : @param $baseURL The base URL of the application
 : @param $resource The resource identifier
 : @param $ref The reference identifying a single citable unit
 : @param $start The start reference of a range
 : @param $end The end reference of a range
 : @param $down The requested traversal depth
 : @param $tree The citation tree identifier
 : @param $lang The requested language
 : @return The navigation endpoint URI template
 :)
declare function dts-util:buildNavigationURI(
    $baseURL as xs:string,
    $resource as xs:string?,
    $ref as xs:string?,
    $start as xs:string?,
    $end as xs:string?,
    $down as xs:integer?,
    $tree as xs:string?,
    $lang as xs:string?
) as xs:string {
    let $parameters := map {
        "resource": $resource,
        "ref": $ref,
        "start": $start,
        "end": $end,
        "down": $down,
        "tree": $tree,
        "lang": $lang
    }
    let $parameterNames := ("resource", "ref", "start", "end", "down", "tree", "lang")
    let $assignedParameters :=
        for $parameterName in $parameterNames
        let $value := map:get($parameters, $parameterName)
        where exists($value) and string($value) ne ""
        return $parameterName || "=" || string($value)
    let $templateParameters :=
        for $parameterName in $parameterNames
        let $value := map:get($parameters, $parameterName)
        where empty($value) or string($value) eq ""
        return $parameterName
    return
        $baseURL || "/api/navigation/"
        || (if (exists($assignedParameters)) then "?" || string-join($assignedParameters, "&amp;") else "")
        || (if (exists($templateParameters)) then "{" || (if (exists($assignedParameters)) then "&amp;" else "?") || string-join($templateParameters, ",") || "}" else "")
};

(:~
 : Builds a URI template for the document endpoint, explicitly assigning
 : parameters whose values are supplied.
 :
 : @param $baseURL The base URL of the application
 : @param $resource The resource identifier
 : @param $ref The reference identifying a single citable unit
 : @param $start The start reference of a range
 : @param $end The end reference of a range
 : @param $tree The citation tree identifier
 : @param $mediaType The requested response media type
 : @param $lang The requested language
 : @param $idPrefix The prefix to add to output identifiers
 : @param $htmlProfile The requested HTML profile
 : @param $unwrap Whether the DTS wrapper should be removed from the XML response
 : @return The document endpoint URI template
 :)
declare function dts-util:buildDocumentURI(
    $baseURL as xs:string,
    $resource as xs:string?,
    $ref as xs:string?,
    $start as xs:string?,
    $end as xs:string?,
    $tree as xs:string?,
    $mediaType as xs:string?,
    $lang as xs:string?,
    $idPrefix as xs:string?,
    $htmlProfile as xs:string?,
    $unwrap as xs:boolean?
) as xs:string {
    let $parameters := map {
        "resource": $resource,
        "ref": $ref,
        "start": $start,
        "end": $end,
        "tree": $tree,
        "mediaType": $mediaType,
        "lang": $lang,
        "idPrefix": $idPrefix,
        "htmlProfile": $htmlProfile,
        "unwrap": $unwrap
    }
    let $parameterNames := ("resource", "ref", "start", "end", "tree", "mediaType", "lang", "idPrefix", "htmlProfile", "unwrap")
    let $assignedParameters :=
        for $parameterName in $parameterNames
        let $value := map:get($parameters, $parameterName)
        where exists($value) and string($value) ne ""
        return $parameterName || "=" || string($value)
    let $templateParameters :=
        for $parameterName in $parameterNames
        let $value := map:get($parameters, $parameterName)
        where empty($value) or string($value) eq ""
        return $parameterName
    return
        $baseURL || "/api/document/"
        || (if (exists($assignedParameters)) then "?" || string-join($assignedParameters, "&amp;") else "")
        || (if (exists($templateParameters)) then "{" || (if (exists($assignedParameters)) then "&amp;" else "?") || string-join($templateParameters, ",") || "}" else "")
};