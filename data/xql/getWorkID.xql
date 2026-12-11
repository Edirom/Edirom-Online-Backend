xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
: Returns the ID of the first work of an Edition if the given ID is not valid.
:
: If the edition document at the given URI contains a work with the given ID, that ID
: is returned unchanged. Otherwise the ID is determined by work:findWorkID().
:
: @param $uri URI of the edition document (request parameter)
: @param $workId ID of the work to validate (request parameter)
: @return the valid work ID as plain text
:
: @author <a href="mailto:roewenstrunk@edirom.de">Daniel Röwenstrunk</a>
:)

(: IMPORTS ================================================================= :)

import module namespace work = "http://www.edirom.de/xquery/work" at "../xqm/work.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace edirom = "http://www.edirom.de/ns/1.3";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:media-type "text/plain";
declare option output:method "text";

(: QUERY BODY ============================================================== :)

let $uri := request:get-parameter('uri', '')
let $workId := request:get-parameter('workId', '')
let $doc := eutil:getDoc($uri)
return
    if ($doc//edirom:work[@xml:id = $workId]) then
        ($workId)
    else
        (work:findWorkID($uri))