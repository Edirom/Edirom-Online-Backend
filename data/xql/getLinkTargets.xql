xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the details of several link targets at once, the batch version of getLinkTarget.xql.
 : The parameter "uri" may be repeated (GET or POST). The result is a JSON array in the order of
 : the requested URIs. Each entry is the result of getLinkTarget.xql plus the key "uri" holding the
 : requested URI. The optional "edition" parameter identifies the edition context for preferences.
 : A URI that cannot be resolved yields an entry of type "unknown" with an empty title and no views.
 :)

(: IMPORTS ================================================================= :)

import module namespace request = "http://exist-db.org/xquery/request";

import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";
import module namespace linktarget = "http://www.edirom.de/xquery/linktarget" at "../xqm/linktarget.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace map = "http://www.w3.org/2005/xpath-functions/map";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";

(: OPTION DECLARATIONS ===================================================== :)

declare option output:method "json";
declare option output:media-type "application/json";

(: VARIABLE DECLARATIONS =================================================== :)

(:~
 : The language currently set for the user interface.
 :)
declare variable $lang := eutil:getSetLanguage(());

(:~
 : The requested link target URIs (request parameter "uri", may occur multiple times).
 :)
declare variable $uris := request:get-parameter('uri', ());

(:~
 : The URI of the edition from the optional request parameter "edition".
 :)
declare variable $editionUri := edition:getEditionURI(request:get-parameter('edition', ''));

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Resolves a single link target and adds the requested URI to the result.
 : Any error during resolution is caught and mapped to an "unknown" placeholder entry.
 :
 : @param $uri the URI of the link target
 : @param $editionUri the URI of the edition context, used for preferences
 : @return the link target details with an additional key "uri", or a placeholder
 :         of type "unknown" if the target cannot be resolved
 :)
declare function local:getLinkTarget($uri as xs:string, $editionUri as xs:string?) as map(*) {
    try {
        map:put(linktarget:details($uri, $lang, $editionUri), 'uri', $uri)
    } catch * {
        map {
            'uri': $uri,
            'type': 'unknown',
            'title': '',
            'views': array {}
        }
    }
};

(: QUERY BODY ============================================================== :)

array {
    for $uri in $uris
    return
        local:getLinkTarget($uri, $editionUri)
}