xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the concordances of a work as JSON.
 :
 : A concordance consists of optional groups, each with connections, and optional top-level
 : connections. Labels are localized using the language set for the session. Concordances,
 : groups and connections with an @xml:lang other than the requested language are left out.
 : The ID of a connection with a @sameAs is the ID of the connection it references, so that
 : all language variants of a connection share one ID.
 :
 : Request parameters:
 :   - id: URI of the MEI document
 :   - workId: xml:id of the work
 :   - lang: language code (optional, defaults to the language set for the session)
 :
 : @return a JSON array of objects with the keys "id", "name", "groups" and "connections"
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

(:~ Language code used for localized names. :)
declare variable $lang := eutil:getSetLanguage(());

(: QUERY BODY ============================================================== :)

let $id := request:get-parameter('id', '')
let $mei := eutil:getDoc($id)
let $workId := request:get-parameter('workId', '')
let $work := $mei/id($workId)

return
    concordance:getConcordances($work, $lang)
