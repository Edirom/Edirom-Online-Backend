xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 :  Returns a JSON sequence with all annotations on a specific page.
 :
 :  The page is an mei:surface of a source. Annotations are found through the zones of the surface,
 :  the measures and staves pointing to those zones via @facs, and embedded SVG elements.
 :
 :  Request parameters:
 :  <ul>
 :    <li><code>uri</code>: xmldb-URI of the source</li>
 :    <li><code>pageId</code>: xml:id of the mei:surface</li>
 :    <li><code>edition</code>: xmldb-URI of the Edirom edition file</li>
 :    <li><code>mode</code>: optional; <code>taxonomies</code> adds taxonomy information</li>
 :  </ul>
 :
 :  @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
 :  @author <a href="mailto:bohl@edirom.de">Benjamin W. Bohl</a>
 :)


(: IMPORTS ================================================================= :)

import module namespace functx = "http://www.functx.com";

import module namespace annotation = "http://www.edirom.de/xquery/annotation" at "../xqm/annotation.xqm";
import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";


(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace ft = "http://exist-db.org/xquery/lucene";
declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace svg = "http://www.w3.org/2000/svg";
declare namespace xlink = "http://www.w3.org/1999/xlink";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";


(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";


(: VARIABLE DECLARATIONS =================================================== :)

(:~ Request parameter <code>uri</code>: the xmldb-URI of the source. :)
declare variable $sourceUri := request:get-parameter('uri', '');

(:~ Request parameter <code>edition</code>: the xmldb-URI of the Edirom edition file. :)
declare variable $edition := request:get-parameter('edition', '');

(:~ Request parameter <code>pageId</code>: the xml:id of the mei:surface. :)
declare variable $surfaceId := request:get-parameter('pageId', '');

(:~ Request parameter <code>mode</code>; the value <code>taxonomies</code> adds taxonomy classes to each annotation. :)
declare variable $mode := request:get-parameter('mode', '');


(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Returns a JSON array of annotations
 :
 : Each annotation becomes a map with the keys <code>id</code>, <code>plist</code>,
 : <code>svgList</code>, <code>fn</code>, <code>uri</code>, <code>priority</code> and
 : <code>categories</code>. In <code>taxonomies</code> mode the key <code>taxonomyClasses</code>
 : is added.
 :
 : @param $sourceUriSharp the xmldb-uri of a mei-source with a trailing #
 : @param $surfaceId the xml:id of a mei:surface element (currently not used in the function body)
 : @param $annotations the mei:annot elements to consider
 : @param $elems the zones, measures, staves and SVG elements of the page that annotations may reference
 :
 : @return a JSON array of annotations
 :)
declare function local:getAnnotations($sourceUriSharp as xs:string, $surfaceId as xs:string, $annotations as element()*, $elems as element()*) as array(*)* {
    array {
        for $annotation in $annotations
        
        let $id := $annotation/string(@xml:id)
        
        let $uri := concat('xmldb:exist://', document-uri($annotation/root()), '#', $id)
        
        let $classes := tokenize(replace(normalize-space($annotation/@class), '#', ''), ' ')
        
        let $prio := $annotation/mei:ptr[@type = "priority"]/replace(@target, '#', '') || $classes[starts-with(., 'ediromAnnotPrio')]
        
        let $cat := $annotation/mei:ptr[@type = "categories"]/replace(@target, '#', '') || string-join($classes[contains(., 'annotation.category.')], ' ')
        
        let $taxonomyClasses := string-join(annotation:get-class-idrefs-as-sequence($annotation), ' ')

        let $plist.raw :=
            for $p in tokenize(normalize-space($annotation/@plist), ' ')
            let $p.noSharp := replace($p, '#', '')
            return
                if (starts-with($p, $sourceUriSharp)) then
                    (substring-after($p, $sourceUriSharp))
                else if ($elems/@xml:id[. = $p.noSharp] or $elems/@id[. = $p.noSharp]) then
                    ($p.noSharp)
                else
                    ()
        
        let $svgList as array(*)* := local:getAnnotSVGs($id, $plist.raw, $elems)
        
        let $plist as array(*)* := local:getParticipants($id, $plist.raw, $elems)

        let $baseMap := map {
            'id': $id,
            'plist': $plist,
            'svgList': $svgList,
            'fn': 'loadLink("' || $uri || '")',
            'uri': $uri,
            'priority': $prio,
            'categories': $cat            
        }

        let $taxonomiesMap := map {
            'taxonomyClasses': $taxonomyClasses
        }
        
        return
            if($mode eq 'taxonomies') then (
                map:merge((
                    $baseMap,
                    $taxonomiesMap
                ))
            )
            else (
                $baseMap
            )
    }
};


(:~
 : Returns all annotations in all works of an edirom-edition containing references to a list of IDs from one source
 :
 : Both full references (<code>uri#id</code>) and local references (<code>#id</code>) are considered.
 : Duplicate results are removed with functx:distinct-deep().
 :
 : @param $edition The xmldb-uri to the edirom-edition file
 : @param $uri The xmldb-uri to the source-file
 : @param $elemIds The element-IDs to check (most likely measures and zones)
 :
 : @return A sequence of mei:annot elements
 :)
declare function local:findAnnotations($edition as xs:string, $uri as xs:string, $elemIds as xs:string*) as element()* {
    
    (: TODO: search in other documents and in other collections :)
    (: TODO: check if annotations hold URIs or IDRefs :)
    let $annots := edition:collection($edition)//mei:annot
    let $ret :=
        for $id in $elemIds
        
        let $uriPlusId := concat($uri, '#', $id)
        
        let $hashId := '#' || $id
        
        (: all mei:annot elements in the editions 'edition_path' collection :)
        
        return
            (:
             : The first predicate with `contains` is just a rough estimate to narrow down the result set.
             : It uses the index and is fast while the second (exact) predicate is generally too slow
             :)
            $annots[contains(@plist, $uriPlusId)][$uriPlusId = tokenize(@plist, '\s')] |
            $annots[contains(@plist, $hashId)][$hashId = tokenize(@plist, '\s')]
    return functx:distinct-deep($ret)
};

(:~
 : Returns an array of JSON representations of all participants of an annotation
 :
 : @param $annoId The id of the annotation to process
 : @param $plist The list of participants referenced by the annotation
 : @param $elems A sequence of elements which could be relevant
 :
 : @return an array of map objects with the keys "id", "type", "ulx", "uly", "lrx", and "lry" 
 :)
declare function local:getParticipants($annoId as xs:string, $plist as xs:string*, $elems as element()*) as array(*)* {
    
    let $participants := $elems[@xml:id = $plist]
    
    return
        array {
            for $p in $participants
            
            let $coord := local:getCoordinates($p)
            
            return
                map {
                    'id': 'annotation__' || string($p/@xml:id),
                    'type': if($p/@type != '') then string($p/@type) else local-name($p),
                    'ulx': $coord[1],
                    'uly': $coord[2],
                    'lrx': $coord[3],
                    'lry': $coord[4]
                }
        }
};

(:~
 : Returns an array of JSON representations of all SVGs of an annotation
 :
 : @param $annoId The id of the annotation to process
 : @param $plist The list of participants referenced by the annotation
 : @param $elems A sequence of elements which could be relevant
 :
 : @return an array of map objects with the keys "id" and "svg"
 :)
declare function local:getAnnotSVGs($annoId as xs:string, $plist as xs:string*, $elems as element()*) as array(*)* {
    
    let $participants := $elems[@id = $plist]
    
    return
        array {
            for $svg in $participants
            
            let $id := $svg/@id
            
            return
                map {
                    'id': $annoId || '__' || $id,
                    'svg': $svg
                }
        }
};

(:~
 : Reads the coordinates of an element referenced from an mei:annot/@plist
 : If the element name is 'measure' or 'staff' these will be fetched from
 : a zone referenced with the @facs attribute
 : If the zone does not have an @ulx attribute or if there is no zone being referenced
 : the function will return -1 as a value for all coordinates
 :
 : @param $participant The element to process
 :
 : @return A sequence with coordinates (ulx, uly, lrx, lry)
 : @error A fallback sequence with -1 as all values: (-1, -1, -1, -1)
:)
declare function local:getCoordinates($participant as element()) as xs:integer+ {

    let $zone :=
        if (name($participant) = 'measure' or name($participant) = 'staff') then
            ($participant/root()/id(substring($participant/@facs, 2)))
        else
            ($participant)
    
    return
        if ($zone/@ulx) then
            (number($zone/@ulx), number($zone/@uly), number($zone/@lrx), number($zone/@lry))
        else
            (-1, -1, -1, -1)
};


(: QUERY BODY ============================================================== :)

let $sourceUriSharp := concat($sourceUri, '#')

let $mei := eutil:getDoc($sourceUri)

let $surface := $mei/id($surfaceId)

let $zones := $surface//mei:zone

(: all children of the source’s MEI file that in their @facs contain a token matching any xml:id of $zones,
   e.g., mei:measure elements pointing to an mei:zone that is a child of $surface
:)
let $measureLike :=
    for $id in $zones[@type = 'measure' or @type = 'staff']/string(@xml:id)
    let $ref := concat('#', $id)
    return
        (:
         : The first predicate with `contains` is just a rough estimate to narrow down the result set.
         : It uses the index and is fast while the second (exact) predicate is generally too slow
         :)
        $mei//*[contains(@facs, $ref)][$ref = tokenize(@facs, '\s+')]

let $svgLike := $surface//svg:svg

let $targetLike := $zones | $measureLike | $svgLike

let $targetLikeIds := $zones/@xml:id | $measureLike/@xml:id | $svgLike/@id

let $annotations := local:findAnnotations($edition, $sourceUri, $targetLikeIds)

let $annots := local:getAnnotations($sourceUriSharp, $surfaceId, $annotations, $targetLike)

return
    $annots