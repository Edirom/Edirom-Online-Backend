xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Returns the details of a single link target as JSON, as provided by linktarget:details.
 : The request parameter "uri" is the URI of the link target. The optional parameter "edition"
 : identifies the edition context for preferences. For several targets at once, see
 : getLinkTargets.xql.
 :)

(: IMPORTS ================================================================= :)

import module namespace request = "http://exist-db.org/xquery/request";

import module namespace edition = "http://www.edirom.de/xquery/edition" at "../xqm/edition.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "../xqm/eutil.xqm";
import module namespace linktarget = "http://www.edirom.de/xquery/linktarget" at "../xqm/linktarget.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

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
 : The URI of the requested link target (request parameter "uri").
 :)
declare variable $uri := request:get-parameter('uri', '');

(:~
 : The URI of the edition from the optional request parameter "edition".
 :)
declare variable $editionUri := edition:getEditionURI(request:get-parameter('edition', ''));

(: QUERY BODY ============================================================== :)

linktarget:details($uri, $lang, $editionUri)