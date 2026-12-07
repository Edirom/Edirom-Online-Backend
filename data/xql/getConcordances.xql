xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns a JSON representation of all Concordances of a Work.
 :)

(: IMPORTS ================================================================= :)

import module namespace concordance = "http://www.edirom.de/xquery/concordance" at "../xqm/concordance.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";

(: VARIABLE DECLARATIONS =================================================== :)

declare variable $lang := eutil:getSetLanguage(());

(: QUERY BODY ============================================================== :)

let $id := request:get-parameter('id', '')
let $mei := eutil:getDoc($id)
let $workId := request:get-parameter('workId', '')
let $work := $mei/id($workId)

return
    concordance:getConcordances($work, $lang)
