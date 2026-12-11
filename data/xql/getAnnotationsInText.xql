xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
    Returns a JSON sequence with all annotations in a specific text.

    The annotations are looked up in the given edition. An annotation is returned if its
    @plist references the text identified by the request parameter <code>uri</code>.

    Request parameters:
    <ul>
        <li><code>edition</code>: xmldb-URI of the Edirom edition file</li>
        <li><code>uri</code>: URI of the text to search annotations for</li>
        <li><code>mode</code>: optional; <code>taxonomies</code> adds taxonomy information</li>
    </ul>

    @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
:)

(: IMPORTS ================================================================= :)

import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace annotation = "http://www.edirom.de/xquery/annotation" at "../xqm/annotation.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace ft = "http://exist-db.org/xquery/lucene";
declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace xlink = "http://www.w3.org/1999/xlink";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";

(: VARIABLE DECLARATIONS =================================================== :)

(:~ Request parameter <code>mode</code>; the value <code>taxonomies</code> adds taxonomy classes to each annotation. :)
declare variable $mode := request:get-parameter('mode', '');

(: FUNCTION DECLARATIONS =================================================== :)

(:~
    Finds all annotations in an edition that reference a specific text.

    @param $uri The URI of the text; it is used as a regular expression to match against @plist
    @param $edition The xmldb-URI of the Edirom edition file
    @return A sequence of mei:annot elements
:)
declare function local:findAnnotations($uri as xs:string, $edition as xs:string) as element(mei:annot)* {
    
    (: TODO: check if annotations hold URIs or IDRefs :)
    edition:collection($edition)//mei:annot[matches(@plist, $uri)]
};

(:~
    Creates the JSON representation of a sequence of annotations.

    Each annotation becomes a map with the keys <code>id</code>, <code>plist</code>,
    <code>svgList</code> (always empty here), <code>fn</code>, <code>uri</code>,
    <code>priority</code> and <code>categories</code>. In <code>taxonomies</code> mode the key
    <code>taxonomyClasses</code> is added.

    @param $uriSharp The URI of the text with a trailing '#'; only @plist entries starting with it are kept
    @param $annotations The mei:annot elements to process
    @return An array of maps, one per annotation
:)
declare function local:getAnnotations($uriSharp as xs:string, $annotations as element()*) as array(*) {
    array {
        for $annotation in $annotations
        let $id := $annotation/string(@xml:id)
        let $uri := concat('xmldb:exist://', document-uri($annotation/root()), '#', $id)
        let $classes := tokenize(replace(normalize-space($annotation/@class), '#', ''), ' ')
        let $prio := $annotation/mei:ptr[@type = "priority"]/replace(@target, '#', '') || $classes[starts-with(., 'ediromAnnotPrio')]
        let $cat := $annotation/mei:ptr[@type = "categories"]/replace(@target, '#', '') || string-join($classes[contains(., 'annotation.category.')], ' ')
        let $taxonomyClasses := string-join(annotation:get-class-idrefs-as-sequence($annotation), ' ')
        let $plist as array(*) :=
            array {
                for $p in tokenize($annotation/@plist, '\s+')
                where starts-with($p, $uriSharp)
                return
                    map {
                        'id': concat( $id, '__', substring-after($p, $uriSharp))
                    }
            }
        let $baseMap := map {
            'id': $id,
            'plist': $plist,
            'svgList': [],
            'fn': 'loadLink("' || $uri || '")',
            'uri': $uri,
            'priority': $prio,
            'categories': $cat
        }
        let $taxonomiesMap := map {
            'taxonomyClasses': $taxonomyClasses
        }
        return
            if ($mode eq 'taxonomies') then
                map:merge((
                    $baseMap,
                    $taxonomiesMap
                ))
            else
                $baseMap
    }
};

(: QUERY BODY ============================================================== :)

let $edition := request:get-parameter('edition', '')
let $uri := request:get-parameter('uri', '')
let $uriSharp := concat($uri, '#')
let $annotations := local:findAnnotations($uri,$edition)

return 
    local:getAnnotations($uriSharp, $annotations)