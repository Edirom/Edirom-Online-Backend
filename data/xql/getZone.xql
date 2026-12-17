xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
    Returns a JSON representation of a zone.

    Request parameters:
    "uri" is the URI of the source document, "zoneId" is the @xml:id of the zone.
    The result is a JSON object with the keys "zoneId", "pageId" (the @xml:id of the surface
    containing the zone) and the zone coordinates "ulx", "uly", "lrx" and "lry".

    @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
:)

(: IMPORTS ================================================================= :)

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";
import module namespace source = "http://www.edirom.de/xquery/source" at "../xqm/source.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace xlink = "http://www.w3.org/1999/xlink";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";

(: QUERY BODY ============================================================== :)

let $uri := request:get-parameter('uri', '')
let $zoneId := request:get-parameter('zoneId', '')

let $mei := eutil:getDoc($uri)
let $zone := $mei/id($zoneId)
let $surface := source:getSurfaceForZone($mei, $zoneId)

return (
    map {
        'zoneId': $zone/string(@xml:id),
        'pageId': $surface/string(@xml:id),
        'ulx': $zone/string(@ulx),
        'uly': $zone/string(@uly),
        'lrx': $zone/string(@lrx),
        'lry': $zone/string(@lry)
        }
)