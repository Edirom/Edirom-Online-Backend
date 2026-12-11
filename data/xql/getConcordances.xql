xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the concordances of a work as JSON.
 :
 : A concordance consists of optional groups, each with connections, and optional top-level
 : connections. Labels are localized using the language set for the session.
 :
 : Request parameters:
 :   - id: URI of the MEI document
 :   - workId: xml:id of the work
 :
 : @return a JSON array of objects with the keys "id", "name", "groups" and "connections"
 :)

(: IMPORTS ================================================================= :)

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace edirom = "http://www.edirom.de/ns/1.3";
declare namespace mei = "http://www.music-encoding.org/ns/mei";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace xlink = "http://www.w3.org/1999/xlink";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";

(: VARIABLE DECLARATIONS =================================================== :)

(:~ Language code used for localized names. :)
declare variable $lang := eutil:getSetLanguage(());

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Returns the xml:id of an element, or a generated ID if it has none or it is empty.
 :
 : @param $element The element to identify
 : @return The ID as xs:string
 :)
declare function local:getId($element as element()) as xs:string {
    let $id := $element/string(@xml:id)
    return
        if (normalize-space($id) != "") then
            $id
        else
            generate-id($element)
};

(:~
 : Returns the groups container of a parent element.
 :
 : @param $parent The element that may contain an edirom:groups child
 : @return A map with the keys "label" and "groups", or the empty sequence if there are no groups
 :)
declare function local:getGroups($parent) as map(*)? {
    if ($parent/edirom:groups) then (
        map {
            "label": eutil:getLocalizedName($parent/edirom:groups, $lang),
            "groups": local:getSingleGroups($parent/edirom:groups)
        }
    ) else
        ()
};

(:~
 : Returns the individual groups of an edirom:groups element.
 :
 : @param $parent The edirom:groups element
 : @return An array of maps with the keys "id", "name" and "connections"
 :)
declare function local:getSingleGroups($parent) as array(*)* {
    array {
        for $group in $parent/edirom:group
        return
            map {
                "id": local:getId($group),
                "name": eutil:getLocalizedName($group, $lang),
                "connections": local:getConnections($group)
            }
    }
};

(:~
 : Returns the connections container of a parent element.
 :
 : @param $parent The element that may contain an edirom:connections child
 : @return A map with the keys "label" and "connections", or the empty sequence if there are none
 :)
declare function local:getConnections($parent) as map(*)? {
    if ($parent/edirom:connections) then (
        map {
            "label": eutil:getLocalizedName($parent/edirom:connections, $lang),
            "connections": local:getSingleConnections($parent/edirom:connections)
        }
    ) else
        ()
};

(:~
 : Returns the individual connections of an edirom:connections element.
 :
 : @param $parent The edirom:connections element
 : @return An array of maps with the keys "id", "name" and "plist"
 :)
declare function local:getSingleConnections($parent) as array(*)* {
    array {
        for $connection in $parent/edirom:connection
        return
            map {
                "id": local:getId($connection),
                "name": $connection/string(@name),
                "plist": $connection/string(@plist)
            }
    }
};

(: QUERY BODY ============================================================== :)

let $id := request:get-parameter('id', '')
let $mei := eutil:getDoc($id)
let $workId := request:get-parameter('workId', '')
let $work := $mei/id($workId)
let $concordances := $work//edirom:concordance

return (
    array {
        for $concordance in $concordances
        return
            map {
                "id": local:getId($concordance),
                "name": eutil:getLocalizedName($concordance, $lang),
                "groups": local:getGroups($concordance),
                "connections": local:getConnections($concordance)
            }
    }
)