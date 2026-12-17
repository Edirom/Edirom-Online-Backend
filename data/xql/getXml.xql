xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns a document or a single element of it as XML.
 :
 : Request parameters:
 :   - uri: URI of the document
 :   - internalId: xml:id of an element inside the document
 :
 : @return the element with the given xml:id, or the whole document if no such element exists
 :)

(: IMPORTS ================================================================= :)

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "xml";
declare option output:media-type "text/xml";
declare option output:omit-xml-declaration "no";
declare option output:indent "yes";

(: QUERY BODY ============================================================== :)

let $uri := request:get-parameter('uri', '')
let $internalId := request:get-parameter('internalId', '')
let $doc := eutil:getDoc($uri)
let $internal := $doc/id($internalId)

return
    if (exists($internal)) then
        ($internal)
    else
        ($doc)