xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the music of a single movement (mdiv) of an MEI document as a new MEI document.
 :
 : The selected mdiv is the one with the given ID, or the first mdiv if no ID is given.
 : It is prepared for rendering with edirom_prepareAnnotsForRendering.xsl and wrapped
 : in an MEI (version 4.0.0) skeleton together with the original MEI header.
 :
 : @param $uri URI of the MEI document (request parameter)
 : @param $movementId optional ID of the mdiv to extract (request parameter)
 : @return an mei element containing the header, an empty facsimile and the prepared mdiv
 :)

(: IMPORTS ================================================================= :)

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace system = "http://exist-db.org/xquery/system";
declare namespace transform = "http://exist-db.org/xquery/transform";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:media-type "application/xml";
declare option output:method "xml";

(: QUERY BODY ============================================================== :)

let $uri := request:get-parameter('uri', '')
let $movementId := request:get-parameter('movementId', '')
let $mei := eutil:getDoc($uri)

let $mdiv :=
    if ($movementId eq '') then
        ($mei//mei:mdiv[1])
    else
        ($mei/id($movementId))

let $data := transform:transform($mdiv, eutil:getDoc($eutil:xsltBase || '/edirom_prepareAnnotsForRendering.xsl'), <parameters/>)

return
    (:TODO eventually dynamically use sources @meiversion? :)
    <mei xmlns="http://www.music-encoding.org/ns/mei"
        xmlns:xlink="http://www.w3.org/1999/xlink"
        meiversion="4.0.0">
        {$mei//mei:meiHead}
        <music>
            <facsimile/>
            <body>
                {$data}
            </body>
        </music>
    </mei>