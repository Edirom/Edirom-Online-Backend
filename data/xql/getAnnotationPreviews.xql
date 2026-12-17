xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
    Returns the HTML for a specific annotation for an AnnotationView.

    The request parameter "uri" is the URI of the annotation, in the form "document#xml:id".
    The optional parameter "edition" identifies the edition context for preferences.
    The result is a JSON object with "success" and "participants", an array with one entry
    per preview. Participants in music sources are grouped into previews of adjacent measures
    or staves on the same page and carry the image parameters for the facsimile detail.
    Participants in texts carry the text of the referenced passage.

    @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
    @author <a href="mailto:bohl@edirom.de">Benjamin W. Bohl</a>
:)

(: IMPORTS ================================================================= :)

import module namespace source = "http://www.edirom.de/xquery/source" at "../xqm/source.xqm";
import module namespace teitext = "http://www.edirom.de/xquery/teitext" at "../xqm/teitext.xqm";
import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";

(: VARIABLE DECLARATIONS =================================================== :)

(:~
 : The language currently set for the user interface.
 :)
declare variable $lang := eutil:getSetLanguage(());

(:~
 : The URI of the edition from the request parameter "edition" (empty if not given).
 :)
declare variable $edition := request:get-parameter('edition', '');

(:~
 : The image server type configured in the edition preferences ("image_server"),
 : e.g. "openseadragon"; any other value is treated as a digilib server.
 :)
declare variable $imageserver := edition:getPreference('image_server', $edition);

(:~
 : The URI of the annotation as "document#xml:id" (request parameter "uri").
 :)
declare variable $uri := request:get-parameter('uri', '');

(:~
 : The base path of the image server, from the edition preference "image_prefix".
 :)
declare variable $imageBasePath := edition:getPreference('image_prefix', $edition);

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Tokenizes the value of an annotation and gets attributes of each participant
 :
 : @param $annot an mei:annot element
 :
 : @return a map{} with the attributes of all participants
 :)
declare function local:getParticipants($annot as element()) as map(*)* {

    (: an @plist may name the same participant more than once; a repeated participant is not a
       second thing to show, and left in it would both multiply the grouping work below and
       inflate the measure counts of the ranges built from it :)
    let $participants := distinct-values(tokenize(normalize-space($annot/@plist), ' '))

    (: get distinct document uris referenced in @plist :)
    let $docs :=
        distinct-values(
            for $p in $participants
            return substring-before($p, '#')
        )

    return
        for $doc in $docs
        order by $doc
        return
            if (source:isSource($doc)) then
                (: filter participants starting with matching doc uri and call getSourceParticipants :)
                (local:getSourceParticipants($participants[starts-with(., $doc)], $doc))
            else if (teitext:isText($doc)) then
                (local:getTextParticipants($participants[starts-with(., $doc)], $doc))
            else ()
};

(:~
 : Returns the details of annotation participants that point into a text document.
 : Each participant yields one map with the type "text", the text label and the passage content.
 :
 : @param $participants the participant URIs ("document#id") pointing to $doc
 : @param $doc the URI of the text document
 :
 : @return one map per participant
 :)
declare function local:getTextParticipants($participants as xs:string*, $doc as xs:string) as map(*)* {

    for $participant in $participants
    let $id := substring-after($participant, '#')
    let $hiddenData := concat('uri:', $doc, '__$$__participantId:', $id)
    return
        map {
            'type': 'text',
            'label': 'Textstelle',
            'mdiv': '',
            'part': '',
            'page': '',
            'source': teitext:getLabel($doc, $edition),
            'siglum': '',
            'digilibBaseParams': '',
            'digilibSizeParams': '',
            'hiddenData': $hiddenData,
            'content': normalize-space(local:getTextNoteContent($doc, $id)),
            'linkUri': $participant
        }
};

(:~
 : Gets the text content of a referenced element in a text document.
 : If the element itself has no content, the content of the nearest preceding sibling
 : with content is used.
 :
 : @param $doc the URI of the text document
 : @param $id the @xml:id of the referenced element
 :
 : @return the text content
 :)
declare function local:getTextNoteContent($doc as xs:string, $id as xs:string) as xs:string {
    let $elem := eutil:getDoc($doc)/id($id)
    let $content := data($elem)
    return
        if (string-length($content) gt 0)
        then
            ($content)
        else
            (local:getTextNotePrecedingContent($elem))
};

(:~
 : Recursively walks the preceding siblings of an element until one has text content.
 :
 : @param $elem the element without content
 :
 : @return the text content of the nearest preceding sibling that has any
 :)
declare function local:getTextNotePrecedingContent($elem as element()) as xs:string {
    let $preceding := $elem/preceding-sibling::*[1]
    let $content := data($preceding)
    return
        if (string-length($content) gt 0)
        then
            ($content)
        else
            (local:getTextNotePrecedingContent($preceding))
};

(:~
 : This function returns a sequence of maps with details of annotation participants from a specific music source
 :
 : @param $participants a prefiltered sequence of annotation URIs pointing to $doc
 : @param $doc a URI pointing to the MEI document
 :)
declare function local:getSourceParticipants($participants as xs:string*, $doc as xs:string) as map(*)* {

    (: local:groupParticipants() chains participants by comparing each to its predecessor, so it
       can group a run of adjacent measures only if the sequence is in document order. An @plist
       is not required to be ordered, so sort here — before grouping, and before the indices in
       the combination strings are resolved back to participants further down. :)
    let $participants :=
        for $participant in $participants
        let $elem := local:getElement($participant)
        order by count($elem/preceding::*)
        return
            $participant

    (: group participants :)
    let $combs := local:groupParticipants($participants, $doc)

    return

        for $comb in distinct-values($combs)
        let $partIndices := tokenize($comb, '-')

        let $elems :=
            for $p in distinct-values($partIndices)
            let $relevant.participant := $participants[starts-with(., $doc)][number($p)]
            let $element.id := substring-after($relevant.participant, '#')
            let $elem := local:getElement($relevant.participant)
            (:return if(exists($elem)) then(local-name($elem)) else($relevant.participant):)
            where exists($elem)
            order by count($elem/preceding::*)
            return
                $elem

        let $zones :=
            for $elem in $elems
            return
                local:getZone($elem)

        let $type := local:getType($zones)
        let $label := local:getItemLabel($elems)

        let $mdiv := '' (: TODO if($elem/ancestor-or-self::mei:mdiv) then($elem/ancestor-or-self::mei:mdiv/@label) else(''):)
        let $page := source:getSurfaceTitle($zones[1]/parent::mei:surface)

        let $sourceLabel := source:getLabel($doc, $edition)
        let $siglum := ($elems[1]/root()//mei:*[@type eq 'siglum'])[1]/text()

        let $part :=
            string-join(
                distinct-values(
                    for $e in $elems
                    return
                        $e/ancestor::mei:part/string(@label)),
            '-')

        let $graphic := $zones[1]/../mei:graphic[@type = 'facsimile']
        let $imgWidth := number($graphic/@width)
        let $imgHeight := number($graphic/@height)

        let $digilibBaseParams := local:getImageAreaPath($imageBasePath, $graphic)
        let $rect := local:getBoundingZone($zones)

        let $digilibSizeParams := local:getImageAreaParams($rect, $imgWidth, $imgHeight)

        let $hiddenData := map {
            'width': number($rect/@lrx) - number($rect/@ulx),
            'height': number($rect/@lry) - number($rect/@uly),
            'x': number($rect/@ulx),
            'y': number($rect/@uly),
            'origH': $imgHeight,
            'origW': $imgWidth
        }

        let $linkUri := concat('xmldb:exist://', document-uri($graphic/root()), '#', local:getSourceLinkTarget($elems))

        where count($elems) gt 0

        return
            map {
                'type': $type,
                'label': $label,
                'mdiv': $mdiv,
                'part': $part,
                'page': $page,
                'source': $sourceLabel,
                'siglum': $siglum,
                'digilibBaseParams': $digilibBaseParams,
                'digilibSizeParams': $digilibSizeParams,
                'hiddenData': $hiddenData,
                'content': '',
                'linkUri': $linkUri
            }
};

(:~
 : Builds the link target for a preview in a music source.
 : A zone links to its own @xml:id. A group of several elements links to the first element
 : in document order, extended by a "tstamp2" range covering the remaining elements as measures.
 :
 : @param $elems the elements of one preview
 :
 : @return the link target (an @xml:id, optionally with a tstamp2 query), or the empty sequence
 :)
declare function local:getSourceLinkTarget($elems as node()*) as xs:string? {
    if (local-name($elems[1]) eq 'zone')
    then
        ($elems[1]/data(@xml:id))
    else
        if (count($elems) > 1)
        then
            let $elemsSorted :=
                for $elem in $elems
                order by count($elem/preceding::*)
                return
                    $elem
            return
                concat($elemsSorted[1]/@xml:id, '?tstamp2=', (count($elems) - 1), 'm+0')
        else
            ($elems[1]/data(@xml:id))
};

(:~
 : Groups the participants of one document into the previews to be shown for them
 :
 : $participants arrives in document order, so a preview is a maximal run of adjacent
 : participants that belong together, and deciding that pairwise in a single left-to-right pass
 : is enough. The former implementation instead enumerated, for every participant, every
 : combination of the later participants it could reach, and then discarded all but the maximal
 : ones - which is exponential in the number of participants and made annotations of a few dozen
 : measures time out.
 :
 : @param $participants the participants pointing into $doc, in document order
 : @param $doc a URI pointing to the MEI document
 :
 : @return one '-'-separated list of participant positions per preview
 :)
declare function local:groupParticipants($participants as xs:string*, $doc as xs:string) as xs:string* {

    (: one map per participant, so that positions stay aligned with $participants even where a
       participant does not resolve :)
    let $items :=
        for $p in $participants
        let $elem := eutil:getDoc($doc)/id(substring-after($p, '#'))
        return
            map {
                'elem': $elem,
                'zone': if (exists($elem)) then local:getZone($elem) else ()
            }

    let $isStart :=
        for $i in 1 to count($items)
        return
            if ($i eq 1) then
                true()
            else
                not(local:isSamePreview($items[$i - 1]('elem'), $items[$i - 1]('zone'),
                                        $items[$i]('elem'), $items[$i]('zone')))

    let $starts := index-of($isStart, true())

    return
        for $start at $s in $starts
        let $end := ($starts[$s + 1] - 1, count($items))[1]
        return
            string-join(($start to $end) ! string(.), '-')
};

(:~
 : Decides whether two participants adjacent in document order belong into the same preview,
 : i.e. whether they are measures or staves whose zones sit next to each other on one page
 :
 : @param $elem1 the earlier participant
 : @param $zone1 the zone of $elem1
 : @param $elem2 the later participant
 : @param $zone2 the zone of $elem2
 :
 : @return true if both belong into one preview
 :)
declare function local:isSamePreview($elem1 as element()?, $zone1 as element()?, $elem2 as element()?, $zone2 as element()?) as xs:boolean {
    exists($zone1) and exists($zone2)
        and (local-name($elem1) eq 'measure' or local-name($elem1) eq 'staff')
        and (local-name($elem2) eq 'measure' or local-name($elem2) eq 'staff')
        and local:compareZones($zone1, $zone2)
};

(:~
 : Checks whether two zones are on the same page and overlap or touch each other.
 :
 : @param $zone1 the first zone
 : @param $zone2 the second zone
 :
 : @return true if both zones share the same surface and their rectangles intersect
 :)
declare function local:compareZones($zone1 as element(), $zone2 as element()) as xs:boolean {

    (: node identity, not deep-equal: two zones are on one page iff they hang off the very same
       mei:surface. Comparing the surfaces by value instead was both far more expensive - a full
       subtree comparison of every zone on the page, per pair of participants - and wrong for two
       pages that happen to be encoded identically. :)
    let $samePage := $zone1/.. is $zone2/..
    let $overlapping := not(
        number($zone1/@ulx) gt number($zone2/@lrx) or
        number($zone1/@lrx) lt number($zone2/@ulx) or
        number($zone1/@uly) gt number($zone2/@lry) or
        number($zone1/@lry) lt number($zone2/@uly)
    )

    return
        $samePage and $overlapping
};

(:~
 : Resolves a participant URI to the element it points to.
 :
 : @param $uri a participant URI of the form "document#xml:id"
 :
 : @return the referenced element, or the empty sequence if it cannot be found
 :)
declare function local:getElement($uri as xs:string) as element()? {
    let $doc := substring-before($uri, '#')
    let $id := substring-after($uri, '#')

    return
        eutil:getDoc($doc)/id($id)
};

(: TODO: in Modul auslagern :)
(:~
    Gets the zone holding the graphical representation of an element

    @param $elem The element for which the graphical representation shall be found

    @return The zone element
:)
declare function local:getZone($elem as element()) as element()? {
    if ($elem/@facs) then (
        let $zoneId := replace($elem/@facs, '^#', '')
        return
            $elem/root()/id($zoneId)
    )
    else
        $elem
};

(:~
 : Returns type of a zone
 :
 : @param $zones the zones of a preview; only the first one is considered
 :
 : @return the @type of the first zone
 :)
declare function local:getType($zones as element()*) as xs:string? {
    $zones[1]/data(@type) (: TODO: besser machen (sagt Daniel) :)
};

(:~
 : Computes the smallest rectangle that encloses all given zones.
 :
 : @param $zones the zones to enclose
 :
 : @return a new mei:zone with the minimal ulx/uly and the maximal lrx/lry
 :)
declare function local:getBoundingZone($zones as element()*) as element() {
    <mei:zone
        ulx="{min($zones/@ulx)}"
        uly="{min($zones/@uly)}"
        lrx="{max($zones/@lrx)}"
        lry="{max($zones/@lry)}"/>
};

(: TODO: in Modul auslagern :)
(:~
 : Builds the image server path for a facsimile graphic.
 : An absolute target (starting with "http") is returned unchanged. Otherwise the target is
 : appended to the base path: for the "openseadragon" image server "/" is replaced by "!",
 : for any other server (digilib) a trailing "?" is added so that parameters can follow.
 :
 : @param $basePath the base path of the image server
 : @param $graphic the mei:graphic element of the facsimile
 :
 : @return the image path or URL
 :)
declare function local:getImageAreaPath($basePath as xs:string, $graphic as element()?) as xs:string {

    let $imagePath := string($graphic/@target)
    let $imgWidth := number($graphic/@width)
    let $imgHeight := number($graphic/@height)
    let $isAbsolute := starts-with($imagePath, 'http')

    let $fields := ()

    return
        if ($isAbsolute) then
            $imagePath
        else
            switch ($imageserver)
                case 'openseadragon'
                    return concat($basePath, translate($imagePath, '/', '!'))
                default
                    return concat($basePath, $imagePath, '?')

};

(: TODO: in Modul auslagern :)
(:~
    This function generates an image path for a specific zone on an image.
    Based on a path prefix and a width.

    @param $zone The zone with coordinates on the image
    @param $imgWidth The width the image should be loaded with
    @param $imgHeight The height the image should be loaded with

    @return A URL pointing to an image based as xs:string
:)
declare function local:getImageAreaParams($zone as element()?, $imgWidth as xs:double, $imgHeight as xs:double) as xs:string {
    let $graphic := $zone/../mei:graphic[@type = 'facsimile']

    let $imgX := number($zone/@ulx)
    let $imgY := number($zone/@uly)
    let $w := number($zone/@lrx) - number($zone/@ulx)
    let $h := number($zone/@lry) - number($zone/@uly)

    let $wx := $imgX div $imgWidth
    let $wy := $imgY div $imgHeight
    let $ww := $w div $imgWidth
    let $wh := $h div $imgHeight

    return
        concat('&amp;amp;wx=', $wx, '&amp;amp;wy=', $wy, '&amp;amp;ww=', $ww, '&amp;amp;wh=', $wh, '&amp;amp;mo=fit')
};

(:~
 : Builds the display label for the elements of a preview, e.g. "Bar 5", "Bars 5-8" or
 : "Detail (p. 3)". Elements are grouped by type, and the labels are localized with
 : eutil:getLanguageString. For staves the label also contains the staff abbreviation, and
 : a measure with a multi-rest is labelled with the full range it spans.
 :
 : @param $elems the elements of one preview (measures, staves or zones)
 :
 : @return the labels of all element types, joined by a space
 :)
declare function local:getItemLabel($elems as element()*) as xs:string {
    let $language := edition:getLanguage($edition)

    return
        string-join((
            for $type in distinct-values(
                for $elem in $elems
                return local-name($elem))

            let $items :=
                for $elem in $elems
                return
                    if (local-name($elem) eq $type) then
                        $elem
                    else
                        ()

            let $item1Label := if ($items[1]/@label) then $items[1]/string(@label) else $items[1]/string(@n)

            let $itemLabelMultiRestSensitive :=
                if ($items[1]//mei:multiRest) then
                    ($item1Label || '–' || number($items[1]/@n) + number($items[1]//mei:multiRest/@num) - 1)
                else
                    $item1Label

            return
                if (local-name($items[1]) eq 'measure') then (
                    if (count($items) gt 1) then
                        (eutil:getLanguageString('Bars_from_to', ($item1Label, if ($items[last()]/@label) then $items[last()]/string(@label) else $items[last()]/string(@n)), $language))
                    else
                        (eutil:getLanguageString('Bar_n', $itemLabelMultiRestSensitive, $language))
                ) else if (local-name($items[1]) eq 'staff') then (: TODO: $itemLabelMultiRestSensitive also for staffs? :) (
                    if (count($items) gt 1) then (
                        let $measureLabels := distinct-values(
                            for $m in $items/ancestor::mei:measure
                            return if ($m/@label) then $m/string(@label) else $m/string(@n)
                        )

                        let $label :=
                            if (count($measureLabels) gt 1) then
                                (concat(eutil:getLanguageString('Bars', (), $lang), ' ', $measureLabels[1], '-', $measureLabels[last()]))
                            else (
                                concat(eutil:getLanguageString('Bar', (), $lang), ' ', $measureLabels[1])
                            )

                        return
                            concat($label, ' (', string-join($items/preceding::mei:staffDef[@n = $items[1]/@n][1]/@label.abbr, ', '), ')')
                    ) else (
                        let $m := $items[1]/ancestor::mei:measure
                        return
                            concat(eutil:getLanguageString('Bar', (), $lang), ' ', (if ($m/@label) then $m/string(@label) else $m/string(@n)), ' (', $items[1]/preceding::mei:staffDef[@n = $items[1]/@n][1]/@label.abbr, ')')
                    )

                ) else if (local-name($items[1]) eq 'zone') then (
                    if (count($items) gt 1) then (
                        (:Dieser Fall sollte nicht vorkommen, da freie zones nicht zusammengefasst werden dürfen:)
                    ) else (
                        let $surf := $items[1]/parent::mei:surface
                        return
                            concat(eutil:getLanguageString('Detail', (), $lang), ' (', eutil:getLanguageString('Abbrev_page', (), $lang), ' ', source:getSurfaceTitle($surf), ')')
                    )
                ) else ()
        ), ' ')

};

let $docUri := substring-before($uri, '#')
let $internalId := substring-after($uri, '#')
let $doc := eutil:getDoc($docUri)
let $annot := $doc/id($internalId)

let $map := map {
    'success': true(),
    'participants': array {local:getParticipants($annot)}
}

return
    $map