xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 :  Returns a JSON array with the annotations that reference elements of a Verovio rendering.
 :
 :  The Verovio view shows annotations encoded inside the measures of the rendered file
 :  (see edirom_prepareAnnotsForRendering.xsl). This endpoint adds the annotations kept in
 :  other files of the edition (e.g. the work file) whose @plist points to the measures of
 :  the current page.
 :
 :  Request parameters:
 :  <ul>
 :    <li><code>uri</code>: xmldb-URI of the rendered MEI file</li>
 :    <li><code>edition</code>: xmldb-URI of the Edirom edition file</li>
 :    <li><code>elementIds</code>: xml:ids of the rendered elements (e.g. measures), separated by spaces or commas</li>
 :  </ul>
 :)


(: IMPORTS ================================================================= :)

import module namespace annotation = "http://www.edirom.de/xquery/annotation" at "../xqm/annotation.xqm";
import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";


(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";


(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";


(: VARIABLE DECLARATIONS =================================================== :)

(:~ Request parameter <code>edition</code>: the xmldb-URI of the Edirom edition file. :)
declare variable $edition := request:get-parameter('edition', '');

(:~ Request parameter <code>elementIds</code>: the xml:ids of the rendered elements. :)
declare variable $elementIds := tokenize(normalize-space(translate(request:get-parameter('elementIds', ''), ',', ' ')), ' ');

(:~ Request parameter <code>uri</code>: the xmldb-URI of the rendered MEI file. :)
declare variable $uri := request:get-parameter('uri', '');


(: QUERY BODY ============================================================== :)

array {
    if ($uri and exists($elementIds)) then
        (: the `contains` predicate uses the index to narrow down the candidates :)
        annotation:getAnnotationsReferencingElements(
            edition:collection($edition)//mei:annot[contains(@plist, $uri || '#')],
            $uri, $elementIds)
    else
        ()
}
