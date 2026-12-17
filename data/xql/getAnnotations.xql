xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
: Returns a JSON representation of all Annotations of a document.
:
: The result is a map with the keys <code>success</code>, <code>total</code> (number of
: editorial comments in the document) and <code>annotations</code>. In <code>taxonomies</code>
: mode the keys <code>fields</code> (all keys used by the annotations) and
: <code>emptyFields</code> (keys that are empty in every annotation) are added.
:
: Request parameters:
: <ul>
:   <li><code>edition</code>: xmldb-URI of the Edirom edition file</li>
:   <li><code>uri</code>: URI of the document; a fragment after '#' is ignored</li>
:   <li><code>mode</code>: optional; <code>taxonomies</code> adds taxonomy information</li>
: </ul>
:
: @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
: @author Benjamin W. Bohl <b.w.bohl@gmail.com>
:)


(: IMPORTS ================================================================= :)

import module namespace annotation = "http://www.edirom.de/xquery/annotation" at "../xqm/annotation.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";


(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace mei = "http://www.music-encoding.org/ns/mei";

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";

declare namespace request = "http://exist-db.org/xquery/request";


(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";

declare option output:media-type "application/json";


(: VARIABLE DECLARATIONS =================================================== :)

(:~ Request parameter <code>edition</code>: the xmldb-URI of the Edirom edition file. :)
declare variable $EDITION := request:get-parameter('edition', '');

(:~ Request parameter <code>uri</code>: the URI of the document whose annotations are returned. :)
declare variable $URI := request:get-parameter('uri', '');

(:~ Request parameter <code>mode</code>; the value <code>taxonomies</code> enables the taxonomy output. :)
declare variable $MODE := request:get-parameter('mode', '');


(: QUERY BODY ============================================================= :)

let $uri :=
    if (contains($URI, '#')) then
        (substring-before($URI, '#'))
    else
        ($URI)

let $doc := eutil:getDoc($uri)

let $annotations := annotation:annotationsToJSON($uri, $EDITION, $MODE)

let $annotationFields := distinct-values(for $a in $annotations return map:keys($a))

let $emptyFields :=
    for $fieldName in $annotationFields
    where every $annotation in $annotations satisfies (
        map:contains($annotation, $fieldName) and eutil:is-empty($annotation($fieldName))
    )
    return $fieldName

let $baseMap := map {
    'success': true(),
    'total': count($doc//mei:annot[@type = 'editorialComment']),
    'annotations': array {$annotations}
}

(: the flattened 'categories'/'priority' fields are omitted by annotation:annotationsToJSON
   whenever the document's classification is fully expressible as taxonomy fields, so their
   presence in 'fields' is the signal for consumers — no separate 'legacyFields' key needed :)
let $taxonomiesMap := map {
    'fields': array { $annotationFields },
    'emptyFields': array { $emptyFields }
}

(: Return the appropriate result based on the mode :)
return
    if($MODE eq 'taxonomies') then (
        map:merge((
            $baseMap,
            $taxonomiesMap
        ))
    )
    else (
        $baseMap
    )