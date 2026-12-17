xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the pages (surfaces) of a source as a JSON array.
 : The request parameter "uri" is the URI of the source document. For MEI sources, each
 : mei:surface yields an object with "id", "path" (facsimile target), "name", "width" and
 : "height". If the document has no mei:surface, tei:surface elements are used instead, taking
 : the first tei:graphic of each and stripping the "px" unit from width and height.
 :)

(: IMPORTS ================================================================= :)

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";
import module namespace source = "http://www.edirom.de/xquery/source" at "../xqm/source.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace img = "http://www.edirom.de/ns/image";
declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace tei = "http://www.tei-c.org/ns/1.0";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";

(: QUERY BODY ============================================================== :)

let $uri := request:get-parameter('uri', '')
let $mei := eutil:getDoc($uri)

let $ret :=
    for $surface in $mei//mei:surface
    (:let $image := eutil:getDoc($surface/mei:graphic[@type='facsimile']/string(@target))/img:image:)
    let $graphic := $surface/mei:graphic[@type = 'facsimile']
    return
            map {
                'id': $surface/string(@xml:id),
                'path': $graphic/string(@target),
                'name': source:getSurfaceTitle($surface),
                'width': $graphic/string(@width),
                'height': $graphic/string(@height)
            }

let $ret :=
    if (count($ret) = 0) then (
        for $surface in $mei//tei:surface
        let $graphic := $surface/tei:graphic[1]
        return
                map {
                    'id': $surface/string(@xml:id),
                    'path': $graphic/string(@url),
                    'name': source:getSurfaceTitle($surface),
                    'width': replace($graphic/string(@width), 'px', ''),
                    'height': replace($graphic/string(@height), 'px', '')
                }
    ) else
    ($ret)

return
    $ret