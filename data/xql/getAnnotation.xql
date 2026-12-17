xquery version "3.1";

(:
 : Copyright: For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the HTML for an annotation, either for the AnnotationView or for a tooltip.
 :
 : The output contains a meta box (priority, categories, sigla, annotation ID) and a content box
 : with the localized title and annotation content.
 :
 : Request parameters:
 : - uri: URI of the annotation in the form 'documentUri#annotationId'
 : - target: 'view' for the full AnnotationView; any other value yields the tooltip variant
 : - edition: URI of the current Edition
 :
 : @return An HTML div with class 'annotView' (view) or 'annotTip' (tooltip)
 :)

(: IMPORTS ================================================================= :)

import module namespace annotation = "http://www.edirom.de/xquery/annotation" at "../xqm/annotation.xqm";
import module namespace doc = "http://www.edirom.de/xquery/document" at "../xqm/document.xqm";
import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";
import module namespace source = "http://www.edirom.de/xquery/source" at "../xqm/source.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace edirom_image = "http://www.edirom.de/ns/image";
declare namespace exist = "http://exist.sourceforge.net/NS/exist";
declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:media-type "text/html";
declare option output:method "xhtml";

(: VARIABLE DECLARATIONS =================================================== :)

(:~ Width in pixels of the preview images. :)
declare variable $imageWidth := 600;

(:~ URI of the current Edition, taken from the request parameter 'edition'. :)
declare variable $edition := request:get-parameter('edition', '');

(:~ Image server type configured in the Edition preferences, e.g. 'digilib'. :)
declare variable $imageserver := edition:getPreference('image_server', $edition);

(:~ Base URL prefix of the images, configured in the Edition preferences. :)
declare variable $imageBasePath := edition:getPreference('image_prefix', $edition);

(:~ The current UI language. :)
declare variable $lang := eutil:getSetLanguage(());

(: FUNCTION DECLARATIONS =================================================== :)

(: TODO: in Modul auslagern :)
(:~
 :  Gets the zone holding the graphical representation of an element.
 :  If the element has no @facs attribute, the element itself is returned.
 :
 :  @param $elem The element for which the graphical representation shall be found
 :  @return The zone element
 :)
declare function local:getZone($elem as element()) as element()? {

    if ($elem/@facs) then (
        let $zoneId := replace($elem/@facs, '^#', '')
        return
            $elem/root()/id($zoneId)
    ) else
        ($elem)
};

(:~
 :  This function gets the label of a given Annotation Priority.
 :  The priority is referenced by a mei:ptr of type 'priority', in the same or another document.
 :
 :  @param $annot the annot with a priority to look for
 :  @return the localized label of the priority, or, if it has no name, its ID
 :)
declare function local:getPriority($annot as node()) {

    let $uri := $annot/mei:ptr[@type eq 'priority']/string(@target)

    let $doc := if (starts-with($uri, '#')) then (
        $annot/root()
    ) else (
        eutil:getDoc(substring-before($uri, '#'))
    )

    let $locID := substring-after($uri, '#')

    let $elem := $doc/id($locID)

    return
        if ($elem/mei:name) then
            (normalize-space(eutil:getLocalizedName($elem, $lang)))
        else
            ($locID)
};

(:~
 :  This function gets the labels of all Annotation categories.
 :  The categories are referenced by a mei:ptr of type 'categories' (space-separated targets).
 :
 :  @param $annot the annot with categories to look for
 :  @return the localized category labels, or, for categories without a name, their IDs
 :)
declare function local:getCategories($annot as node()) {

    let $uris := tokenize($annot/mei:ptr[@type eq 'categories']/string(@target), ' ')

    let $string :=
        for $uri in $uris
        let $doc :=
            if (starts-with($uri, '#')) then (
                $annot/root()
            ) else (
                eutil:getDoc(substring-before($uri, '#'))
            )

    let $locID := substring-after($uri, '#')

    let $elem := $doc/id($locID)

    return
        if ($elem/mei:name) then
            (eutil:getLocalizedName($elem, $lang))
        else
            ($locID)
    return
        $string
};

(: TODO: in Modul auslagern :)
(:~
 :  This function generates an image path for a specific zone on an image.
 :  Based on a path prefix and a width.
 :
 :  @param $basePath The base path prefix for the image database
 :  @param $zone The zone with coordinates on the image
 :  @param $width The width the image should be loaded with
 :  @return A URL pointing to an image based as xs:string
 :)
declare function local:getImageAreaPath($basePath as xs:string, $zone as element()?, $width as xs:integer) as xs:string {

    let $graphic := $zone/../mei:graphic[@type = 'facsimile']

    let $imgX := number($zone/@ulx)
    let $imgY := number($zone/@uly)
    let $w := number($zone/@lrx) - number($zone/@ulx)
    let $h := number($zone/@lry) - number($zone/@uly)

    let $imagePath := $graphic/@target
    let $imgWidth := number($graphic/@width)
    let $imgHeight := number($graphic/@height)

    let $wx := $imgX div $imgWidth
    let $wy := $imgY div $imgHeight
    let $ww := $w div $imgWidth
    let $wh := $h div $imgHeight

    return
        concat($basePath, $imagePath, '?dw=', $width, '&amp;amp;dh=', $width, '&amp;amp;wx=', $wx, '&amp;amp;wy=', $wy, '&amp;amp;ww=', $ww, '&amp;amp;wh=', $wh, '&amp;amp;mo=fit')
};

(: for tips :)
(:~
 :  This function generates an image path for a specific zone, for use in tooltip previews.
 :  With digilib, the zone is cropped via URL parameters; otherwise the path of the
 :  first tile ('0-0-0.jpg') of the image is returned.
 :
 :  @param $basePath The base path prefix for the image database
 :  @param $zone The zone with coordinates on the image
 :  @param $width The width the image should be loaded with
 :  @param $height The height the image should be loaded with
 :  @return A URL pointing to the image as xs:string
 :)
declare function local:getImageAreaPathForTips($basePath as xs:string, $zone as element()?, $width as xs:integer, $height as xs:integer) as xs:string {
    let $graphic := $zone/../mei:graphic[@type = 'facsimile']

    let $imgX := number($zone/@ulx)
    let $imgY := number($zone/@uly)
    let $w := number($zone/@lrx) - number($zone/@ulx)
    let $h := number($zone/@lry) - number($zone/@uly)

    let $imagePath := $graphic/@target
    let $imgWidth := number($graphic/@width)
    let $imgHeight := number($graphic/@height)

    let $wx := $imgX div $imgWidth
    let $wy := $imgY div $imgHeight
    let $ww := $w div $imgWidth
    let $wh := $h div $imgHeight

    let $cut_path := substring-before($imagePath, '.')

    let $im_path := if ($imageserver = 'digilib')
    then
        (concat($basePath, $imagePath, '?dw=', $width, '&amp;amp;dh=', $height, '&amp;amp;wx=', $wx, '&amp;amp;wy=', $wy, '&amp;amp;ww=', $ww, '&amp;amp;wh=', $wh, '&amp;amp;mo=fit'))
    else
        (
        concat($basePath, $cut_path, '/0-0-0.jpg'))
    return
        $im_path

};

(:~
 :  This function recursively determines the lowest number which's square is higher than
 :  a given number.
 :
 :  @param $i The integer that's increased with every recursive call.
 :  @param $num The integer that's tested.
 :  @return Returns $i if it's square is higher or equals $num.
 :)
declare function local:getLowestSquareBase($i as xs:integer, $num as xs:integer) {

    if ($i * $i lt $num) then
        (local:getLowestSquareBase($i + 1, $num))
    else
        ($i)
};

(:~
 :  This function creates a localized label for an element shown in a preview.
 :  Supported are measures ("Bar n"), staves ("staff label, Bar n") and
 :  zones ("Detail (page n)").
 :
 :  @param $elem The element to create the label for
 :  @return The label as xs:string, or the empty sequence for other element types
 :)
declare function local:getItemLabel($elem as element()) {

    let $name := local-name($elem)
    return (
        if($name = 'measure') then (
                (concat(eutil:getLanguageString('Bar', (), $lang), ' ', if ($elem/@label) then ($elem/@label) else ($elem/@n)))
        ) else
            (),

        if ($name = 'staff') then (
                (concat($elem/preceding::mei:staffDef[@n = $elem/@n][1]/@label.abbr, ', ', eutil:getLanguageString('Bar', (), $lang), ' ', $elem/ancestor::mei:measure/@n))
        ) else
            (),

        if ($name = 'zone') then (
                (concat(eutil:getLanguageString('Detail', (), $lang), ' (', eutil:getLanguageString('Abbrev_page', (), $lang), ' ', $elem/parent::mei:surface/@n, ')'))
        ) else
            ()
    )
};

(:~
 :  This function creates the preview items shown in an annotation tooltip.
 :  Each participant is resolved to its zone and rendered as an image detail with a label.
 :  The item size depends on the zone proportions: tall zones are placed side by side,
 :  wide zones are stacked, and mixed sets are arranged in a square grid.
 :
 :  @param $participants The URIs ('documentUri#id') of the elements referenced by the annotation
 :  @return A sequence of div elements (class 'previewItem'), one per zone
 :)
declare function local:calculatePreviewsForTip($participants as xs:string*) {

    let $areaWidth := 204
    let $areaHeight := 254

    let $elems :=
        for $pUri in $participants
        return
            eutil:getDoc(substring-before($pUri, '#'))/id(substring-after($pUri, '#'))

    let $zones :=
        for $elem in $elems
        return
            local:getZone($elem)

    let $tall := some $zone in $zones
        satisfies (number($zone/@lry) - number($zone/@uly) gt 2 * (number($zone/@lrx) - number($zone/@ulx)))

    let $wide := some $zone in $zones
        satisfies (2 * (number($zone/@lry) - number($zone/@uly)) lt number($zone/@lrx) - number($zone/@ulx))

    let $w :=
        if ($tall and not($wide)) then
            (round(10000 div count($zones)) div 100)
        else (
            if ($wide and not($tall)) then
                (100)
            else
                (round(10000 div local:getLowestSquareBase(1, count($zones))) div 100)
        )

    let $h :=
        if ($tall and not($wide)) then
            (100)
        else (
            if ($wide and not($tall)) then
                (round(10000 div count($zones)) div 100)
            else
                (round(10000 div local:getLowestSquareBase(1, count($zones))) div 100)
        )

    let $width := floor($areaWidth * $w div 100)

    let $height := floor($areaHeight * $h div 100)

    for $zone in $zones
    let $e := $elems[substring(@facs, 2) = $zone/@xml:id][1]

    let $e :=
        if ($e) then
            ($e)
        else
            ($zone)

    let $test :=
        if ($imageserver = 'digilib') then (
            <div
                class="previewItem"
                style="width: {$width - (round(100 div $w))}px; height: {$height - round(100 div $h)}px;">
                <div
                    class="imgBox">
                    <img
                        src="{local:getImageAreaPathForTips($imageBasePath, $zone, $width - 4, $height - 4)}"
                        class="previewImg"/>
                </div>
                <div
                    class="label">{local:getItemLabel($e)}</div>
            </div>
        ) else (
            <div
                class="previewItem"
                style="width: {256}px; height: {256}px;">
                <div
                    class="imgBox">
                    <img
                        src="{local:getImageAreaPathForTips($imageBasePath, $zone, $width - 4, $height - 4)}"
                        class="previewImg"/>
                </div>
                <div
                    class="label">{local:getItemLabel($e)}</div>
            </div>
        )

    return
        $test
};

let $uri := request:get-parameter('uri', '')

let $target := request:get-parameter('target', '')

let $docUri := substring-before($uri, '#')

let $internalId := substring-after($uri, '#')

let $doc := eutil:getDoc($docUri)

let $annot := $doc/id($internalId)

let $participants := annotation:getParticipants($annot)

let $priority := local:getPriority($annot)

let $priorityLabel := eutil:getLanguageString('view.window.AnnotationView_Priority', (), $lang)

let $categories := local:getCategories($annot)

let $categoriesLabel :=
    if (count($categories) gt 1) then
        eutil:getLanguageString('view.window.AnnotationView_Categories', (), $lang)
    else
        eutil:getLanguageString('view.window.AnnotationView_Category', (), $lang)

let $sources := doc:getDocumentsLabelsAsArray($participants, $edition)

let $sourcesLabel :=
    if (count($sources) gt 1) then
        eutil:getLanguageString('view.window.AnnotationView_Sources', (), $lang)
    else
        eutil:getLanguageString('view.window.AnnotationView_Source', (), $lang)

let $sigla := source:getSiglaAsArray($participants)

let $siglaLabel :=
    if (count($sigla) gt 1) then            
        eutil:getLanguageString('view.window.AnnotationView_Sigla', (), $lang)
    else
        eutil:getLanguageString('view.window.AnnotationView_Siglum', (), $lang)

let $annotIDlabel := eutil:getLanguageString('view.window.AnnotationView_AnnotationID', (), $lang)

return
    if ($target eq 'view') then (
        <div class="annotView">
            <div class="metaBox">
                <div class="property priority">
                    <div class="key">{$priorityLabel}</div>
                    <div class="value">{$priority}</div>
                </div>
                <div class="property categories">
                    <div class="key">{$categoriesLabel}</div>
                    <div class="value">{string-join($categories, ', ')}</div>
                </div>
                <!--<div class="property sourceLabel">
                    <div class="key">{$sourcesLabel}</div>
                    <div class="value">{string-join($sources, ', ')}</div>
                </div>-->
                <div class="property sourceSiglums">
                    <div class="key">{$siglaLabel}</div>
                    <div class="value">{string-join($sigla, ', ')}</div>
                </div>
                <div class="property annotID">
                    <div class="key">{$annotIDlabel}</div>
                    <div class="value">{$internalId}</div>
                </div>
            </div>
            <div class="contentBox">
                <h1>{eutil:getLocalizedName($annot, $lang)}</h1>
                {annotation:getContent($annot, '', $edition)}
            </div>

            <!-- <div class="previewArea">
                {

                 if($imageserver = 'digilib') then (
                    for $pUri in tokenize($annot/string(@plist), ' ')
                    let $elem := eutil:getDoc(substring-before($pUri, '#'))/id(substring-after($pUri, '#'))
                    let $zone := local:getZone($elem)
                        return
                        <div class="previewItem">
                            <div class="imgBox">
                                <img src="{local:getImageAreaPath($imageBasePath, $zone, $imageWidth)}" class="previewImg" onclick="loadLink('{$pUri}')" />
                                <input type="hidden" class="previewImgData" value="{concat('{width:', number($zone/@lrx) - number($zone/@ulx), ', height:', number($zone/@lry) - number($zone/@uly), '}')}"/>
                            </div>
                            <div class="label">{eutil:getLanguageString('Bar', (), $lang)}</div>
                        </div>

                  )
                else(
                    for $pUri in tokenize($annot/string(@plist), ' ')
                    let $elem := eutil:getDoc(substring-before($pUri, '#'))/id(substring-after($pUri, '#'))
                    let $zone := local:getZone($elem)
                    return
                    <div class="previewItem">
                            <div class="imgBox">
                                <img src="{local:getImageAreaPath($imageBasePath, $zone, $imageWidth)}" class="previewImg" onclick="loadLink('{$pUri}')" />
                                <input type="hidden" class="previewImgData" value="{concat('{width:', number($zone/@lrx) - number($zone/@ulx), ', height:', number($zone/@lry) - number($zone/@uly), '}')}"/>
                            </div>
                            <div class="label">{concat(eutil:getLanguageString('Bar', (), $lang), ' ', $elem/@n)}</div>
                        </div>
                    )

                }
            </div>-->

        </div>
    ) else (
        <div class="annotTip">
            <div class="metaBox">
                <div class="property priority">
                    <div class="key">{$priorityLabel}</div>
                    <div class="value">{$priority}</div>
                </div>
                <div class="property categories">
                    <div class="key">{$categoriesLabel}</div>
                    <div class="value">{string-join($categories, ', ')}</div>
                </div>
                <!--<div class="property sourceLabel">
                    <div class="key">{$sourcesLabel}</div>
                    <div class="value">{string-join($sources, ', ')}</div>
                </div>-->
                <div class="property sourceSiglums">
                    <div class="key">{$siglaLabel}</div>
                    <div class="value">{string-join($sigla, ', ')}</div>
                </div>
                <div class="property annotID">
                    <div class="key">{$annotIDlabel}</div>
                    <div class="value">{$internalId}</div>
                </div>
            </div>
            <div class="contentBox">
                {
                    for $a in (if($annot/mei:annot) then ($annot/mei:annot) else ($annot))
                        
                        let $title := eutil:getLocalizedTitle($annot, $lang, '')

                        return (
                            if ($title!='') then (
                                <h1>{$title}</h1>,
                                annotation:getContent($a, '', $edition)
                            ) else (
                                annotation:getContent($a, '', $edition)
                            )
                        )
                }
            </div>
            <!-- <div class="previewArea">
                {
                    local:calculatePreviewsForTip(tokenize($annot/string(@plist),' '))

                }
            </div>-->
        </div>

        )