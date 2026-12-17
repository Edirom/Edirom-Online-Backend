xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the overlays defined in an MEI document as JSON.
 :
 : An overlay is an mei:annot element with @type="overlay".
 :
 : @param $uri URI of the MEI document (request parameter)
 : @return a JSON array of objects with the keys "id" (the annot's xml:id) and "name" (its title)
 :)

(: IMPORTS ================================================================= :)

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace xlink = "http://www.w3.org/1999/xlink";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";

(: QUERY BODY ============================================================== :)

let $uri := request:get-parameter('uri', '')
let $mei := eutil:getDoc($uri)

let $overlays as array(*)* :=
    array {
        for $overlay in $mei//mei:annot[@type = 'overlay']
        return
            map {
                'id': $overlay/string(@xml:id),
                'name': string($overlay/mei:title)
        }
    }

return
    $overlays